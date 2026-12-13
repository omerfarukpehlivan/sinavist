import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:sinavist/core/config/supabase_config.dart';
import 'package:sinavist/core/utils/uuid_v4.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Kuyruktaki bir işlemin sonucu.
enum OutboxOpOutcome {
  /// Sunucu kaydı aldı; işlem kuyruktan silinir.
  done,

  /// Geçici hata (ağ yok, zaman aşımı); işlem kuyrukta kalır ve tekrar denenir.
  retry,

  /// Kalıcı hata (geçersiz veri, tablo yok); tekrar denemek anlamsız, silinir.
  drop,
}

/// Bir işlemin yürütülme sonucu ve (varsa) sunucu yanıtı.
class OutboxOpResult {
  final OutboxOpOutcome outcome;
  final Object? response;

  const OutboxOpResult(this.outcome, [this.response]);

  static const retry = OutboxOpResult(OutboxOpOutcome.retry);
  static const drop = OutboxOpResult(OutboxOpOutcome.drop);
}

/// Diskte saklanan, buluta gönderilmeyi bekleyen tek bir işlem.
class SyncOutboxOp {
  final String id;
  final String type;
  final String userId;
  final Map<String, dynamic> payload;

  /// Aynı anahtarlı eski işlem varsa yenisi onun yerine geçer (ör. yarım test).
  final String? dedupeKey;
  final DateTime createdAt;
  final int attempts;

  const SyncOutboxOp({
    required this.id,
    required this.type,
    required this.userId,
    required this.payload,
    required this.createdAt,
    this.dedupeKey,
    this.attempts = 0,
  });

  SyncOutboxOp withAttempt() => SyncOutboxOp(
    id: id,
    type: type,
    userId: userId,
    payload: payload,
    createdAt: createdAt,
    dedupeKey: dedupeKey,
    attempts: attempts + 1,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'type': type,
    'user_id': userId,
    'payload': payload,
    'dedupe_key': dedupeKey,
    'created_at': createdAt.toUtc().toIso8601String(),
    'attempts': attempts,
  };

  static SyncOutboxOp? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id']?.toString() ?? '';
    final type = raw['type']?.toString() ?? '';
    final userId = raw['user_id']?.toString() ?? '';
    final payload = raw['payload'];
    if (id.isEmpty || type.isEmpty || userId.isEmpty || payload is! Map) {
      return null;
    }
    return SyncOutboxOp(
      id: id,
      type: type,
      userId: userId,
      payload: Map<String, dynamic>.from(payload),
      dedupeKey: raw['dedupe_key']?.toString(),
      createdAt:
          DateTime.tryParse(raw['created_at']?.toString() ?? '') ??
          DateTime.now().toUtc(),
      attempts: (raw['attempts'] as num?)?.toInt() ?? 0,
    );
  }
}

/// İşlemi sunucuya ileten fonksiyon (Repository katmanı sağlar).
typedef OutboxExecutor = Future<OutboxOpResult> Function(SyncOutboxOp op);

/// Çevrimdışıyken biriken bulut yazmalarını diske kaydeden ve bağlantı/uygulama
/// öne gelince sırayla gönderen kalıcı kuyruk (`TASK-187`).
///
/// Web/Angular karşılığı: Service Worker'daki "Background Sync" kuyruğu veya
/// IndexedDB'de tutulan bir "outbox" tablosu.
///
/// - İşlemler `SharedPreferences`'ta JSON listesi olarak saklanır; uygulama
///   kapansa bile kaybolmaz.
/// - Her işlem kullanıcı id'siyle etiketlenir; yalnızca o kullanıcı oturumdayken
///   gönderilir (hesap değişince başkasının verisi gönderilmez).
/// - Sunucu tarafı işlemler idempotenttir (ör. `record_quiz_result` aynı oturum
///   id'sini ikinci kez uygulamaz); bu yüzden tekrar denemek güvenlidir.
class SyncOutbox with WidgetsBindingObserver {
  SyncOutbox._();

  static final SyncOutbox instance = SyncOutbox._();

  static const String storageKey = 'sinavist_sync_outbox_v1';

  /// Kuyruk sınırsız büyümesin diye en eski işlemler bu sayının üstünde atılır.
  static const int maxOps = 200;

  /// Bu kadar başarısız denemeden sonra işlem bırakılır.
  static const int maxAttempts = 50;

  OutboxExecutor? _executor;
  Future<Map<String, Object?>>? _activeFlush;
  Timer? _retryTimer;
  int _retryStep = 0;
  bool _observing = false;
  int _pendingForCurrentUser = 0;

  /// Kuyruğu sunucuya ileten fonksiyonu bağlar (`CloudSyncRepository`).
  void setExecutor(OutboxExecutor executor) {
    _executor = executor;
  }

  /// Şu anki kullanıcı için bekleyen işlem var mı? (son okuma/yazmaya göre)
  bool get hasPendingForCurrentUser => _pendingForCurrentUser > 0;

  String? get _currentUserId =>
      SupabaseConfig.clientOrNull?.auth.currentUser?.id;

  /// Uygulama yaşam döngüsü dinleyicisini kurar ve bekleyen işlemleri gönderir.
  /// Tekrar çağrılması zararsızdır.
  void start() {
    if (SupabaseConfig.isFlutterTest) return;
    if (!_observing) {
      try {
        WidgetsBinding.instance.addObserver(this);
        _observing = true;
      } catch (_) {}
    }
    _scheduleRetry(const Duration(seconds: 3));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      unawaited(flush());
    }
  }

  /// İşlemi diske ekler. Oturum yoksa (misafir) hiçbir şey yapmaz ve `false` döner.
  Future<bool> enqueue(
    String type,
    Map<String, dynamic> payload, {
    String? dedupeKey,
    String? userId,
  }) async {
    final uid = userId ?? _currentUserId;
    if (uid == null || uid.isEmpty) return false;
    final op = SyncOutboxOp(
      id: generateUuidV4(),
      type: type,
      userId: uid,
      payload: payload,
      dedupeKey: dedupeKey,
      createdAt: DateTime.now().toUtc(),
    );
    final ops = await _load();
    if (dedupeKey != null) {
      ops.removeWhere((o) => o.userId == uid && o.dedupeKey == dedupeKey);
    }
    ops.add(op);
    while (ops.length > maxOps) {
      ops.removeAt(0);
    }
    await _save(ops);
    return true;
  }

  /// Bekleyen işlemleri sırayla gönderir. Aynı anda tek gönderim çalışır.
  /// Dönüş: başarıyla tamamlanan işlem id'si → sunucu yanıtı.
  ///
  /// [userId] yalnızca testlerde oturum kullanıcısının yerine geçer.
  Future<Map<String, Object?>> flush({@visibleForTesting String? userId}) {
    final running = _activeFlush;
    if (running != null) return running;
    final future = _runFlush(userId);
    _activeFlush = future;
    return future.whenComplete(() => _activeFlush = null);
  }

  Future<Map<String, Object?>> _runFlush(String? userIdOverride) async {
    final results = <String, Object?>{};
    final executor = _executor;
    final uid = userIdOverride ?? _currentUserId;
    if (executor == null || uid == null) return results;

    final ops = await _load();
    if (ops.isEmpty) {
      _pendingForCurrentUser = 0;
      return results;
    }

    final remaining = <SyncOutboxOp>[];
    var stopSending = false;
    for (final op in ops) {
      if (op.userId != uid || stopSending) {
        remaining.add(op);
        continue;
      }
      OutboxOpResult result;
      try {
        result = await executor(op);
      } catch (e) {
        debugPrint('[SyncOutbox] ${op.type} hatası: $e');
        result = OutboxOpResult.retry;
      }
      switch (result.outcome) {
        case OutboxOpOutcome.done:
          results[op.id] = result.response;
        case OutboxOpOutcome.drop:
          debugPrint(
            '[SyncOutbox] ${op.type} kalıcı hata nedeniyle bırakıldı.',
          );
        case OutboxOpOutcome.retry:
          final next = op.withAttempt();
          if (next.attempts < maxAttempts) {
            remaining.add(next);
          }
          // Sıra korunmalı (ör. oturum sonra yarım test silme); ilk geçici
          // hatada kalan işlemleri bir sonraki denemeye bırak.
          stopSending = true;
      }
    }

    // Gönderim sürerken eklenen yeni işlemleri koru.
    final latest = await _load();
    final handledIds = ops.map((o) => o.id).toSet();
    final merged = [
      ...remaining,
      ...latest.where((o) => !handledIds.contains(o.id)),
    ];
    await _save(merged);

    if (_pendingForCurrentUser > 0) {
      _retryStep = stopSending ? (_retryStep + 1).clamp(1, 6) : 0;
      final delays = [5, 30, 60, 120, 300, 600];
      _scheduleRetry(Duration(seconds: delays[_retryStep.clamp(0, 5)]));
    } else {
      _retryStep = 0;
    }
    return results;
  }

  void _scheduleRetry(Duration delay) {
    if (SupabaseConfig.isFlutterTest) return;
    _retryTimer?.cancel();
    _retryTimer = Timer(delay, () => unawaited(flush()));
  }

  Future<List<SyncOutboxOp>> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(storageKey);
      if (raw == null || raw.isEmpty) {
        _pendingForCurrentUser = 0;
        return <SyncOutboxOp>[];
      }
      final decoded = jsonDecode(raw);
      if (decoded is! List) return <SyncOutboxOp>[];
      final ops = decoded
          .map(SyncOutboxOp.tryParse)
          .whereType<SyncOutboxOp>()
          .toList();
      _updatePendingCount(ops);
      return ops;
    } catch (e) {
      debugPrint('[SyncOutbox] okuma hatası: $e');
      return <SyncOutboxOp>[];
    }
  }

  Future<void> _save(List<SyncOutboxOp> ops) async {
    _updatePendingCount(ops);
    try {
      final prefs = await SharedPreferences.getInstance();
      if (ops.isEmpty) {
        await prefs.remove(storageKey);
      } else {
        await prefs.setString(
          storageKey,
          jsonEncode(ops.map((o) => o.toJson()).toList()),
        );
      }
    } catch (e) {
      debugPrint('[SyncOutbox] yazma hatası: $e');
    }
  }

  void _updatePendingCount(List<SyncOutboxOp> ops) {
    final uid = _currentUserId;
    _pendingForCurrentUser = uid == null
        ? 0
        : ops.where((o) => o.userId == uid).length;
  }

  /// Test yardımcıları: kuyruğu okur / temizler.
  @visibleForTesting
  Future<List<SyncOutboxOp>> pendingOpsForTest() => _load();

  @visibleForTesting
  Future<void> clearForTest() async {
    _retryTimer?.cancel();
    _activeFlush = null;
    await _save(<SyncOutboxOp>[]);
  }
}
