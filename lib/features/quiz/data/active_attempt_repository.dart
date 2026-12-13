import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sinavist/core/config/supabase_config.dart';
import 'package:sinavist/features/auth/data/auth_notifier.dart';
import 'package:sinavist/features/quiz/data/models/active_attempt.dart';
import 'package:sinavist/features/quiz/data/models/question.dart';
import 'package:sinavist/features/quiz/data/question_repository.dart';
import 'package:sinavist/features/stats/data/cloud_sync_repository.dart';
import 'package:sinavist/features/stats/data/sync_outbox.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Yarım kalan testi cihazda ve bulutta saklayan depo (`TASK-187`).
///
/// Web/Angular karşılığı: hem `localStorage`'a hem de API'ye "taslak kaydet"
/// yapan bir `DraftService`.
///
/// - Her değişiklik anında cihaza yazılır (uygulama kapansa bile kaybolmaz).
/// - Buluta en fazla [cloudDebounce] aralıkla, kalıcı kuyruk (`SyncOutbox`)
///   üzerinden yazılır; test ekranından çıkılınca veya uygulama arka plana
///   geçince hemen gönderilir.
/// - Açılışta yerel ve buluttaki kayıttan `updated_at` değeri yeni olan kazanır
///   (telefonda başlayan test tablette kaldığı yerden açılır).
class ActiveAttemptRepository {
  final CloudSyncRepository cloud;
  final QuestionRepository questions;

  const ActiveAttemptRepository({
    this.cloud = const CloudSyncRepository(),
    this.questions = const QuestionRepository(),
  });

  /// Buluta yazma aralığı (her cevapta istek atmamak için).
  static const Duration cloudDebounce = Duration(seconds: 15);

  static Timer? _cloudTimer;
  static ActiveAttempt? _pendingCloud;

  static String _storageKey(String? userId) =>
      'sinavist_active_attempt_v1_${(userId == null || userId.isEmpty) ? 'guest' : userId}';

  String? get _userId => SupabaseConfig.clientOrNull?.auth.currentUser?.id;

  /// Yerel kopyayı hemen yazar; buluta gidecek kopyayı kalıcı kuyruğa koyar
  /// (aynı anahtarlı eskisinin yerine) ve gönderimi [cloudDebounce] sonra yapar.
  /// Uygulama arka plana geçerse kuyruk kendisi hemen gönderir.
  Future<void> save(ActiveAttempt attempt) async {
    await _saveLocal(attempt);
    if (_userId == null) return;
    await cloud.queueActiveAttemptUpsert(attempt);
    _pendingCloud = attempt;
    _cloudTimer ??= Timer(cloudDebounce, () {
      _cloudTimer = null;
      unawaited(flushCloud());
    });
  }

  /// Kuyruktaki yarım test kaydını hemen göndermeyi dener.
  Future<void> flushCloud() async {
    _cloudTimer?.cancel();
    _cloudTimer = null;
    final pending = _pendingCloud;
    _pendingCloud = null;
    if (pending == null) return;
    await SyncOutbox.instance.flush();
  }

  /// Test bitince veya kullanıcı vazgeçince kaydı cihazdan ve buluttan siler.
  ///
  /// [deleteInCloud] `false` ise yalnızca cihaz kopyası silinir (ör. test sonucu
  /// RPC'si bulut kaydını zaten kapatıyorsa).
  Future<void> clear(String attemptId, {bool deleteInCloud = true}) async {
    if (_pendingCloud?.attemptId == attemptId) {
      _cloudTimer?.cancel();
      _cloudTimer = null;
      _pendingCloud = null;
    }
    final local = await loadLocal();
    if (local == null || local.attemptId == attemptId) {
      await _removeLocal();
    }
    if (deleteInCloud) {
      await cloud.queueActiveAttemptDelete(attemptId);
    }
  }

  /// Cihazdaki yarım test (bu kullanıcı/misafir için).
  Future<ActiveAttempt?> loadLocal() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey(_userId));
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      return decoded is Map
          ? ActiveAttempt.tryParse(Map<String, dynamic>.from(decoded))
          : null;
    } catch (e) {
      debugPrint('[ActiveAttemptRepository] yerel okuma hatası: $e');
      return null;
    }
  }

  /// Yerel ve buluttaki kayıttan daha yeni olanı döndürür.
  Future<ActiveAttempt?> resolveLatest() async {
    final local = await loadLocal();
    final remote = _userId == null ? null : await cloud.fetchActiveAttempt();
    if (remote == null) return local;
    if (local == null || remote.updatedAt.isAfter(local.updatedAt)) {
      await _saveLocal(remote);
      return remote;
    }
    return local;
  }

  /// Kayıttaki soruları aynı sırayla yükler. Bir soru bulunamazsa `null` döner
  /// (ör. yalnızca başka cihazın yerel paketinde olan soru).
  Future<List<Question>?> loadQuestions(ActiveAttempt attempt) async {
    try {
      final fetched = await questions.fetchQuestionsByIds(attempt.questionIds);
      final byId = {for (final q in fetched) q.id: q};
      final ordered = <Question>[];
      for (final id in attempt.questionIds) {
        final q = byId[id];
        if (q == null) return null;
        ordered.add(q);
      }
      return ordered;
    } catch (e) {
      debugPrint('[ActiveAttemptRepository] soru yükleme hatası: $e');
      return null;
    }
  }

  Future<void> _saveLocal(ActiveAttempt attempt) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_storageKey(_userId), jsonEncode(attempt.toJson()));
    } catch (e) {
      debugPrint('[ActiveAttemptRepository] yerel yazma hatası: $e');
    }
  }

  Future<void> _removeLocal() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_storageKey(_userId));
    } catch (_) {}
  }

  /// Testler arası izolasyon.
  @visibleForTesting
  static void resetForTest() {
    _cloudTimer?.cancel();
    _cloudTimer = null;
    _pendingCloud = null;
  }
}

/// "Kaldığın yerden devam et" kartının okuduğu yarım test.
///
/// Web/Angular karşılığı: `resolve` ile sayfa açılırken çekilen veri.
/// Test bitince veya silinince `ref.invalidate(activeAttemptProvider)` ile yenilenir.
final activeAttemptProvider = FutureProvider.autoDispose<ActiveAttempt?>((
  ref,
) async {
  // Oturum açılınca/kapanınca (veya hidrasyon bitince) yeniden çözülür.
  ref.watch(authProvider.select((s) => '${s.userId}|${s.isHydrating}'));
  if (SupabaseConfig.isFlutterTest) return null;
  return const ActiveAttemptRepository().resolveLatest();
});
