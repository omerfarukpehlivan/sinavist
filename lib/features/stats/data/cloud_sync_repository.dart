import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:sinavist/core/config/supabase_config.dart';
import 'package:sinavist/core/network/client_rate_limiter.dart';
import 'package:sinavist/core/utils/uuid_v4.dart';
import 'package:sinavist/features/flashcards/data/models/flashcard_review_progress.dart';
import 'package:sinavist/features/planner/data/models/planner_sync_snapshot.dart';
import 'package:sinavist/features/planner/data/models/study_task.dart';
import 'package:sinavist/features/quiz/data/models/active_attempt.dart';
import 'package:sinavist/features/stats/data/sync_outbox.dart';
import 'package:sinavist/features/stats/data/models/quiz_session_record.dart';
import 'package:sinavist/features/stats/data/models/sync_bundle.dart';
import 'package:sinavist/features/topic_lessons/data/models/topic_lesson_models.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show PostgrestException, SupabaseClient, UserAttributes;

/// Kullanıcının çözdüğü test oturumlarını, soru loglarını, profil istatistiklerini,
/// konu ustalık matrisini ve çalışma planlayıcı görevlerini
/// Supabase PostgreSQL veritabanı ile senkronize eden veri erişim katmanı.
///
/// Web/Angular Karşılığı: `CloudSyncService` / Repository Katmanı.
/// Ağ kesintilerinde veya misafir (offline) modunda sessiz ve güvenli şekilde çalışır.
class CloudSyncRepository {
  /// Soru bazlı analitiklerin tekil HTTP istekleri atmak yerine toplu (bulk) olarak
  /// gönderilmesi için hafızada tutulan kuyruk.
  static final List<Map<String, dynamic>> _attemptQueue = [];

  const CloudSyncRepository();

  /// Kalıcı kuyruğa (`SyncOutbox`) bu deponun yürütücüsünü bağlar.
  /// Uygulama açılışında bir kez çağrılır; tekrar çağrılması zararsızdır.
  static void ensureOutboxReady() {
    SyncOutbox.instance.setExecutor(
      const CloudSyncRepository().executeOutboxOp,
    );
    SyncOutbox.instance.start();
  }

  // ---------------------------------------------------------------------------
  // Açılış paketi (get_sync_bundle) — TASK-189
  // ---------------------------------------------------------------------------

  static SyncBundle? _activeBundle;

  /// Hidrasyon sırasında kullanılan açılış paketi. Doluyken `fetch*` metotları
  /// ağa gitmeden veriyi bu paketten okur; pakette olmayan (değişmemiş) bölüm
  /// için boş/`null` döner ki yerel veri olduğu gibi kalsın.
  ///
  /// Angular/Web karşılığı: `APP_INITIALIZER` sonucunu servislerin ilk
  /// okumasında paylaşan istek-içi önbellek.
  static SyncBundle? get activeBundle => _activeBundle;

  /// Hidrasyon başında paketi etkinleştirir, sonunda `null` ile kapatır.
  static void useBundle(SyncBundle? bundle) => _activeBundle = bundle;

  /// `get_sync_bundle` RPC'si ile açılış paketini tek istekte çeker.
  ///
  /// [since] bir önceki paketin `serverTime` değeridir; verilirse değişmeyen
  /// bölümler pakette yer almaz. RPC kurulmamışsa (migration 19 çalıştırılmadıysa)
  /// veya ağ hatasında `null` döner → çağıran eski sıralı yükleme yoluna düşer.
  Future<SyncBundle?> fetchSyncBundle({String? scope, DateTime? since}) async {
    final client = SupabaseConfig.clientOrNull;
    if (client == null || client.auth.currentUser == null) return null;
    try {
      final response = await client.rpc(
        'get_sync_bundle',
        params: {
          'p_scope': ?scope,
          'p_since': ?since?.toUtc().toIso8601String(),
        },
      );
      return SyncBundle.tryParse(response);
    } catch (e) {
      debugPrint('Supabase get_sync_bundle hatası: $e');
      return null;
    }
  }

  /// Misafir verisini `import_guest_progress` RPC'si ile hesaba aktarır.
  ///
  /// Dönüş: başarıda RPC sonucu; RPC yoksa `{'missing': true}`; ağ/oturum
  /// hatasında `null` (paket saklanır, sonra yeniden denenir).
  Future<Map<String, dynamic>?> importGuestProgress(
    Map<String, dynamic> payload,
  ) async {
    final client = SupabaseConfig.clientOrNull;
    if (client == null || client.auth.currentUser == null) return null;
    try {
      final response = await client.rpc(
        'import_guest_progress',
        params: {'p_payload': payload},
      );
      if (response is Map) return Map<String, dynamic>.from(response);
      return null;
    } on PostgrestException catch (e) {
      debugPrint(
        'Supabase import_guest_progress hatası: ${e.code} ${e.message}',
      );
      if (_isMissingFunction(e)) return const {'missing': true};
      if (_classifyPostgrestError(e).outcome == OutboxOpOutcome.drop) {
        return const {'rejected': true};
      }
      return null;
    } catch (e) {
      debugPrint('Supabase import_guest_progress geçici hata: $e');
      return null;
    }
  }

  /// Tamamlanan test oturumunu kaydeder (`TASK-187`).
  ///
  /// Geriye dönük uyumluluk için korunur; soru logu göndermeden
  /// [recordQuizResult] çağırır.
  Future<void> saveQuizSession(QuizSessionRecord session) async {
    await recordQuizResult(session: session);
  }

  /// Test sonucunu tek bir `record_quiz_result` RPC çağrısıyla kaydeder:
  /// oturum + soru logları + konu ustalığı + XP/seri/günlük sayaç tek transaction.
  ///
  /// İşlem önce diskteki kalıcı kuyruğa yazılır, sonra hemen gönderilmeye
  /// çalışılır. Çevrimdışıysa uygulama kapansa bile kuyrukta kalır ve bağlantı
  /// gelince gönderilir. Oturum id'si istemcide üretildiği için aynı kayıt iki kez
  /// gönderilse bile sunucu yalnızca bir kez uygular.
  ///
  /// Dönüş: sunucu hemen yanıt verdiyse RPC sonucu (`profile` alanıyla), aksi
  /// halde `null` (kayıt kuyrukta bekliyor).
  Future<Map<String, dynamic>?> recordQuizResult({
    required QuizSessionRecord session,
    List<Map<String, dynamic>> attempts = const [],
    String sessionMode = 'topic_quiz',
    String? quizKind,
    String? topic,
    bool applyProfile = true,
  }) async {
    final client = SupabaseConfig.clientOrNull;
    final userId = client?.auth.currentUser?.id;
    if (client == null || userId == null) return null;

    // Bellekte biriken (ör. bilgi kartı) logları da kalıcı kuyruğa taşı.
    await flushQuestionAttempts();

    final sessionId = isUuid(session.id) ? session.id : generateUuidV4();
    final payload = <String, dynamic>{
      'session': {
        'id': sessionId,
        'exam_scope': session.examScope,
        'session_title': session.title,
        'session_mode': sessionMode,
        'quiz_kind': ?quizKind,
        'lesson': session.lesson,
        'topic': ?topic,
        'total_questions': session.totalQuestions,
        'correct_count': session.correctCount,
        'wrong_count': session.wrongCount,
        'empty_count': session.emptyCount,
        'net_score': session.netScore,
        'duration_seconds': session.durationSeconds,
        'completed_at': session.completedAt.toUtc().toIso8601String(),
        'apply_profile': applyProfile,
      },
      'attempts': attempts,
    };

    // Yarım test kaydı artık gereksiz; sunucu RPC'si de siler, eski şemada da silinsin.
    await SyncOutbox.instance.enqueue(outboxDeleteActiveAttempt, {
      'attempt_id': sessionId,
    }, dedupeKey: activeAttemptDedupeKey);
    final queued = await SyncOutbox.instance.enqueue(
      outboxRecordQuizResult,
      payload,
    );
    if (!queued) return null;
    final results = await SyncOutbox.instance.flush();
    for (final response in results.values) {
      if (response is Map && response['session_id']?.toString() == sessionId) {
        return Map<String, dynamic>.from(response);
      }
    }
    return null;
  }

  /// Her çözülen sorunun mikro analitiğini toplu kuyruğa (`_attemptQueue`) ekler.
  ///
  /// Her soru için tekil HTTP isteği göndermek yerine kuyruk 10 adede ulaştığında
  /// veya [flushImmediately] istendiğinde kalıcı kuyruğa (`SyncOutbox`) tek paket
  /// olarak yazar ve gönderir. Testlerdeki sorular bunun yerine
  /// [recordQuizResult] ile oturumla birlikte gider.
  Future<void> saveQuestionAttempt({
    required String questionText,
    required String lesson,
    required String topic,
    required bool isCorrect,
    required int timeSpentSeconds,
    bool flushImmediately = false,
    String? questionId,
    String? selectedAnswer,
    String? correctAnswer,
    String examScope = 'lisans_gk',
  }) async {
    final client = SupabaseConfig.clientOrNull;
    final userId = client?.auth.currentUser?.id;
    if (client == null || userId == null) return;

    final entry = <String, dynamic>{
      'user_id': userId,
      'question_text': questionText,
      'lesson': lesson,
      'topic': topic,
      'exam_scope': examScope,
      'is_correct': isCorrect,
      'time_spent_seconds': timeSpentSeconds,
    };
    if (questionId != null && isUuid(questionId)) {
      entry['question_id'] = questionId;
    }
    if (selectedAnswer != null) entry['selected_answer'] = selectedAnswer;
    if (correctAnswer != null) entry['correct_answer'] = correctAnswer;

    _attemptQueue.add(entry);

    if (flushImmediately || _attemptQueue.length >= 10) {
      await flushQuestionAttempts();
    }
  }

  /// Bellekteki soru loglarını kalıcı kuyruğa tek paket olarak yazar ve gönderir.
  ///
  /// Eskiden gönderim başarısız olursa paket kayboluyordu; artık diskte bekler.
  Future<void> flushQuestionAttempts() async {
    if (_attemptQueue.isEmpty) return;
    final client = SupabaseConfig.clientOrNull;
    if (client == null) {
      _attemptQueue.clear();
      return;
    }

    final batch = List<Map<String, dynamic>>.from(_attemptQueue);
    _attemptQueue.clear();
    final queued = await SyncOutbox.instance.enqueue(outboxInsertAttemptLogs, {
      'rows': batch,
    }, userId: batch.first['user_id']?.toString());
    if (queued) {
      unawaited(SyncOutbox.instance.flush());
    }
  }

  // ---------------------------------------------------------------------------
  // Yarım kalan test (user_active_attempts) — TASK-187
  // ---------------------------------------------------------------------------

  /// Kuyruk işlem türleri (diskte saklanır; değiştirmeyin).
  static const String outboxRecordQuizResult = 'record_quiz_result';
  static const String outboxInsertAttemptLogs = 'insert_attempt_logs';
  static const String outboxUpsertActiveAttempt = 'upsert_active_attempt';
  static const String outboxDeleteActiveAttempt = 'delete_active_attempt';
  static const String outboxUpsertMistake = 'upsert_mistake';
  static const String outboxClaimWelcomeGift = 'claim_welcome_gift';
  static const String outboxClaimAdReward = 'claim_ad_reward';
  static const String outboxRecordInterstitial = 'record_interstitial';

  /// Balayı hoş geldin hediyesini (`claim_welcome_gift`) kalıcı kuyrukla sunucuya iletir.
  ///
  /// Çevrimdışıysa kuyrukta bekler (`null` döner); çevrimiçiyse sunucunun
  /// `{ ok, duplicate, reason?, daily_free_limit, ad_state }` yanıtını döner.
  Future<Map<String, dynamic>?> claimWelcomeGift({
    required String eventId,
    required String platform,
  }) => _enqueueAndFlushAdEvent(
    type: outboxClaimWelcomeGift,
    eventId: eventId,
    platform: platform,
  );

  /// Ödüllü reklam hakkını (`claim_ad_reward`) kalıcı kuyrukla sunucuya iletir.
  Future<Map<String, dynamic>?> claimAdReward({
    required String eventId,
    required String platform,
  }) => _enqueueAndFlushAdEvent(
    type: outboxClaimAdReward,
    eventId: eventId,
    platform: platform,
  );

  /// Geçiş reklamı gösterimini (`record_interstitial`) kalıcı kuyrukla sunucuya kaydeder.
  Future<Map<String, dynamic>?> recordInterstitial({
    required String eventId,
    required String platform,
  }) => _enqueueAndFlushAdEvent(
    type: outboxRecordInterstitial,
    eventId: eventId,
    platform: platform,
  );

  Future<Map<String, dynamic>?> _enqueueAndFlushAdEvent({
    required String type,
    required String eventId,
    required String platform,
  }) async {
    final client = SupabaseConfig.clientOrNull;
    if (client == null || client.auth.currentUser == null) return null;
    final queued = await SyncOutbox.instance.enqueue(type, {
      'event_id': eventId,
      'platform': platform,
    });
    if (!queued) return null;
    final results = await SyncOutbox.instance.flush();
    for (final response in results.values) {
      if (response is Map && response['_event_id']?.toString() == eventId) {
        return Map<String, dynamic>.from(response);
      }
    }
    return null;
  }

  /// Yarım test işlemleri aynı anahtarla kuyruğa girer; yalnızca en sonuncusu kalır.
  static const String activeAttemptDedupeKey = 'active_attempt';

  /// Yarım testi kalıcı kuyruğa yazar (aynı anahtarlı eski kayıt silinir).
  /// [sendNow] `true` ise hemen göndermeyi dener.
  Future<void> queueActiveAttemptUpsert(
    ActiveAttempt attempt, {
    bool sendNow = false,
  }) async {
    final queued = await SyncOutbox.instance.enqueue(
      outboxUpsertActiveAttempt,
      attempt.toJson(),
      dedupeKey: activeAttemptDedupeKey,
    );
    if (queued && sendNow) {
      await SyncOutbox.instance.flush();
    }
  }

  /// Yarım test kaydının buluttan silinmesini kuyruğa yazar ve göndermeyi dener.
  Future<void> queueActiveAttemptDelete(String attemptId) async {
    final queued = await SyncOutbox.instance.enqueue(
      outboxDeleteActiveAttempt,
      {'attempt_id': attemptId},
      dedupeKey: activeAttemptDedupeKey,
    );
    if (queued) {
      unawaited(SyncOutbox.instance.flush());
    }
  }

  /// Buluttaki yarım testi çeker (yoksa veya hata olursa `null`).
  Future<ActiveAttempt?> fetchActiveAttempt() async {
    final client = SupabaseConfig.clientOrNull;
    final userId = client?.auth.currentUser?.id;
    if (client == null || userId == null) return null;
    final bundle = _activeBundle;
    if (bundle != null && bundle.has('active_attempt')) {
      return ActiveAttempt.tryParse(bundle.activeAttempt);
    }
    try {
      final row = await client
          .from('user_active_attempts')
          .select(activeAttemptColumns)
          .eq('user_id', userId)
          .maybeSingle();
      return ActiveAttempt.tryParse(row);
    } catch (e) {
      debugPrint('Supabase fetchActiveAttempt hatası: $e');
      return null;
    }
  }

  @visibleForTesting
  static const String activeAttemptColumns =
      'attempt_id, exam_scope, platform, title, session_mode, quiz_mode, '
      'question_ids, answers, confirmed, flagged, current_index, '
      'max_reached_index, duration_seconds, elapsed_seconds, context, '
      'started_at, updated_at';

  /// Kalıcı kuyruktaki tek bir işlemi Supabase'e iletir (`SyncOutbox` yürütücüsü).
  ///
  /// Hata sınıflandırması: ağ/oturum hataları tekrar denenir; geçersiz veri ve
  /// eksik tablo gibi kalıcı hatalar bırakılır. `record_quiz_result` RPC'si henüz
  /// kurulmamışsa (migration 17 çalıştırılmadıysa) eski doğrudan insert yoluna düşer.
  Future<OutboxOpResult> executeOutboxOp(SyncOutboxOp op) async {
    final client = SupabaseConfig.clientOrNull;
    final userId = client?.auth.currentUser?.id;
    if (client == null || userId == null || userId != op.userId) {
      return OutboxOpResult.retry;
    }
    try {
      switch (op.type) {
        case outboxRecordQuizResult:
          try {
            final response = await client.rpc(
              'record_quiz_result',
              params: {
                'p_session': op.payload['session'],
                'p_attempts': op.payload['attempts'] ?? const [],
              },
            );
            return OutboxOpResult(OutboxOpOutcome.done, response);
          } on PostgrestException catch (e) {
            if (_isMissingFunction(e)) {
              await _legacyRecordQuizResult(client, userId, op.payload);
              return const OutboxOpResult(OutboxOpOutcome.done, {
                'legacy': true,
              });
            }
            rethrow;
          }
        case outboxInsertAttemptLogs:
          final rows = (op.payload['rows'] as List? ?? const [])
              .whereType<Map>()
              .map((r) => Map<String, dynamic>.from(r))
              .toList();
          if (rows.isEmpty) return const OutboxOpResult(OutboxOpOutcome.done);
          await client.from('question_attempt_logs').insert(rows);
          return const OutboxOpResult(OutboxOpOutcome.done);
        case outboxUpsertActiveAttempt:
          final row = Map<String, dynamic>.from(op.payload)
            ..['user_id'] = userId;
          await client
              .from('user_active_attempts')
              .upsert(row, onConflict: 'user_id');
          return const OutboxOpResult(OutboxOpOutcome.done);
        case outboxUpsertMistake:
          final row = Map<String, dynamic>.from(op.payload)
            ..remove('legacy_question_text')
            ..['user_id'] = userId;
          try {
            await client
                .from('user_mistakes')
                .upsert(row, onConflict: 'user_id,exam_scope,question_id');
          } on PostgrestException catch (e) {
            // Tablo yoksa (migration 19 çalıştırılmadıysa) eski log yoluna düş.
            if (e.code == '42P01' || e.code == 'PGRST205') {
              await _legacyMistakeLogUpdate(client, userId, op.payload);
              return const OutboxOpResult(OutboxOpOutcome.done);
            }
            rethrow;
          }
          return const OutboxOpResult(OutboxOpOutcome.done);
        case outboxDeleteActiveAttempt:
          await client
              .from('user_active_attempts')
              .delete()
              .eq('user_id', userId)
              .eq('attempt_id', op.payload['attempt_id'].toString());
          return const OutboxOpResult(OutboxOpOutcome.done);
        case outboxClaimWelcomeGift:
        case outboxClaimAdReward:
        case outboxRecordInterstitial:
          final eventId = op.payload['event_id']?.toString();
          final platform = op.payload['platform']?.toString() ?? 'android';
          if (eventId == null || eventId.isEmpty) {
            return OutboxOpResult.drop;
          }
          try {
            final response = await client.rpc(
              op.type,
              params: {'p_event_id': eventId, 'p_platform': platform},
            );
            final wrapped = response is Map
                ? <String, dynamic>{
                    ...Map<String, dynamic>.from(response),
                    '_event_id': eventId,
                  }
                : <String, dynamic>{'_event_id': eventId};
            return OutboxOpResult(OutboxOpOutcome.done, wrapped);
          } on PostgrestException catch (e) {
            if (_isMissingFunction(e)) {
              return OutboxOpResult.drop;
            }
            rethrow;
          }
        default:
          return OutboxOpResult.drop;
      }
    } on PostgrestException catch (e) {
      debugPrint('Supabase outbox ${op.type} hatası: ${e.code} ${e.message}');
      return _classifyPostgrestError(e);
    } catch (e) {
      debugPrint('Supabase outbox ${op.type} geçici hata: $e');
      return OutboxOpResult.retry;
    }
  }

  static bool _isMissingFunction(PostgrestException e) =>
      e.code == 'PGRST202' ||
      e.code == '42883' ||
      e.message.contains('Could not find the function');

  /// Kalıcı (tekrar denemenin işe yaramayacağı) Postgres/PostgREST hataları.
  static OutboxOpResult _classifyPostgrestError(PostgrestException e) {
    const permanent = {
      '22023', // geçersiz parametre (RPC doğrulaması)
      '22P02', // geçersiz metin → tür dönüşümü
      '23502', // not null ihlali
      '23503', // foreign key ihlali
      '23514', // check kısıtı ihlali
      '42501', // yetki / başka kullanıcının kaydı
      '42P01', // tablo yok (migration çalıştırılmamış)
      'PGRST204', // kolon yok
      'PGRST205', // tablo şema önbelleğinde yok
    };
    if (permanent.contains(e.code)) return OutboxOpResult.drop;
    return OutboxOpResult.retry;
  }

  /// `record_quiz_result` RPC'si yoksa eski yol: oturum + loglar doğrudan insert.
  /// XP/seri bu yolda `syncProfileStats` ile (yerel toplam) gönderilmeye devam eder.
  Future<void> _legacyRecordQuizResult(
    SupabaseClient client,
    String userId,
    Map<String, dynamic> payload,
  ) async {
    final session = Map<String, dynamic>.from(
      payload['session'] as Map? ?? const {},
    );
    final correct = (session['correct_count'] as num?)?.toInt() ?? 0;
    final wrong = (session['wrong_count'] as num?)?.toInt() ?? 0;
    final sessionRow = <String, dynamic>{
      ...session..remove('apply_profile'),
      'user_id': userId,
      'earned_xp': correct * 15 + wrong * 5,
    };
    try {
      await client
          .from('quiz_sessions')
          .upsert(sessionRow, onConflict: 'id', ignoreDuplicates: true);
    } on PostgrestException catch (e) {
      if (e.code != '23505') rethrow;
    }
    final attempts = (payload['attempts'] as List? ?? const [])
        .whereType<Map>()
        .map((a) {
          final row = Map<String, dynamic>.from(a);
          final qid = row['question_id']?.toString();
          return <String, dynamic>{
            'user_id': userId,
            'session_id': session['id'],
            'exam_scope': session['exam_scope'],
            'question_text': row['question_text'] ?? 'Soru',
            'lesson': row['lesson'] ?? 'Genel',
            'topic': row['topic'] ?? 'Genel',
            'is_correct': row['is_correct'] == true,
            'is_empty': row['is_empty'] == true,
            'selected_answer': row['selected_answer'],
            'correct_answer': row['correct_answer'],
            'time_spent_seconds': row['time_spent_seconds'] ?? 0,
            'is_resolved_in_mistakes': row['is_correct'] == true,
            if (qid != null && isUuid(qid)) 'question_id': qid,
          };
        })
        .toList();
    if (attempts.isNotEmpty) {
      await client.from('question_attempt_logs').insert(attempts);
    }
  }

  /// `user_mistakes` yoksa Leitner durumunu eski yoldan (`question_attempt_logs`,
  /// soru metniyle) yazar.
  Future<void> _legacyMistakeLogUpdate(
    SupabaseClient client,
    String userId,
    Map<String, dynamic> payload,
  ) async {
    final text = payload['legacy_question_text']?.toString();
    if (text == null || text.trim().isEmpty) return;
    await client
        .from('question_attempt_logs')
        .update({
          'review_box': payload['review_box'],
          'next_review_at': payload['next_review_at'],
          'box4_streak': payload['box4_streak'],
          'is_resolved_in_mistakes': payload['resolved_at'] != null,
        })
        .eq('user_id', userId)
        .eq('question_text', text);
  }

  /// Kullanıcının toplam XP, lig seviyesi, seri ve günlük hedefini `public.profiles` tablosuna senkronize eder.
  ///
  /// Seri soru çözümü esnasında gereksiz sunucu bombardımanını önlemek için [ClientRateLimiter]
  /// ile en fazla 5 saniyede bir istek atacak şekilde kısıtlanmıştır ([force] = true hariç).
  Future<void> syncProfileStats({
    required int totalXp,
    required String leagueTier,
    required int dailyGoalQuestions,
    int? currentStreakDays,
    int? dailySolvedCount,
    int? dailyFreeLimit,
    bool force = false,
  }) async {
    if (!force) {
      final allowed = ClientRateLimiter.instance.checkAndRecord(
        'sync_profile_stats',
        maxRequests: 1,
        window: const Duration(seconds: 5),
      );
      if (!allowed) {
        return; // Hızlı tekrarlanan güncellemeyi atla
      }
    }

    final client = SupabaseConfig.clientOrNull;
    final userId = client?.auth.currentUser?.id;
    if (client == null || userId == null) return;

    // Kuyrukta bekleyen test sonucu varsa mutlak toplamı şimdi yazma: RPC aynı
    // XP'yi sunucuda ekleyeceği için çift sayılırdı. Kuyruk boşalınca sonraki
    // güncelleme yerel toplamı zaten taşır (TASK-187).
    if (SyncOutbox.instance.hasPendingForCurrentUser) return;

    try {
      final payload = <String, dynamic>{
        'total_xp': totalXp,
        'league_tier': leagueTier,
        'daily_goal_questions': dailyGoalQuestions,
        'last_study_date': DateTime.now().toIso8601String().substring(0, 10),
        'updated_at': DateTime.now().toIso8601String(),
      };
      if (currentStreakDays != null && currentStreakDays > 0) {
        payload['current_streak_days'] = currentStreakDays;
      }
      if (dailySolvedCount != null) {
        payload['daily_solved_count'] = dailySolvedCount;
      }
      if (dailyFreeLimit != null) {
        payload['daily_free_limit'] = dailyFreeLimit;
      }
      await client.from('profiles').update(payload).eq('id', userId);
    } catch (e) {
      debugPrint('Supabase syncProfileStats hatası: $e');
    }
  }

  /// Testler için kuyruğu ve hız sınırlarını temizler.
  static void clearQueueForTest() {
    _attemptQueue.clear();
  }

  @visibleForTesting
  static const String profileColumns =
      'total_xp, current_streak_days, daily_goal_questions, last_study_date, '
      'daily_solved_count, planner_state, target_exam, exam_selection, '
      'study_pace, target_kpss_score, focus_lesson, has_active_study_program, '
      'is_pro, daily_free_limit';
  @visibleForTesting
  static const String sessionColumns =
      'id, session_title, lesson, exam_scope, total_questions, correct_count, '
      'wrong_count, empty_count, net_score, earned_xp, duration_seconds, '
      'completed_at, session_mode';

  /// `study_tasks` tablosunda gerçekten bulunan kolonlar.
  ///
  /// Dikkat: [StudyTask.fromMap] yerel JSON için `target_topic`,
  /// `target_test_number` gibi alanları da okur, ama bunlar Supabase tablosunda
  /// **yoktur**. Var olmayan bir kolonu `.select()` içine yazmak PostgREST'te
  /// `42703` hatası verir ve tüm sorgu boş döner (sessiz veri kaybı).
  /// Web/Angular karşılığı: SQL'de `SELECT olmayan_kolon` yazınca tüm sorgunun
  /// patlaması.
  @visibleForTesting
  static const String studyTaskColumns =
      'id, title, lesson_tag, estimated_minutes, action_type, is_completed, '
      'exam_scope';
  @visibleForTesting
  static const String topicMasteryColumns =
      'lesson, total_solved, total_correct';

  /// Giriş yapmış kullanıcının profil, XP, seri ve PRO durumunu çeker.
  Future<Map<String, dynamic>?> fetchUserProfile() async {
    final client = SupabaseConfig.clientOrNull;
    final userId = client?.auth.currentUser?.id;
    if (client == null || userId == null) return null;

    final bundle = _activeBundle;
    if (bundle != null) {
      if (!bundle.has('profile') && !bundle.has('planner')) return null;
      return {
        ...?bundle.profile,
        if (bundle.has('planner')) 'planner_state': bundle.plannerState ?? {},
      };
    }

    try {
      final response = await client
          .from('profiles')
          .select(profileColumns)
          .eq('id', userId)
          .maybeSingle();
      return response;
    } catch (e) {
      debugPrint('Supabase fetchUserProfile hatası: $e');
      return null;
    }
  }

  /// Giriş yapmış kullanıcının buluttaki geçmiş test oturumlarını çeker.
  Future<List<QuizSessionRecord>> fetchSessionHistory() async {
    final client = SupabaseConfig.clientOrNull;
    final userId = client?.auth.currentUser?.id;
    if (client == null || userId == null) return const [];

    final bundle = _activeBundle;
    if (bundle != null) {
      return bundle.sessions.map(QuizSessionRecord.fromMap).toList();
    }

    try {
      final List<dynamic> response = await client
          .from('quiz_sessions')
          .select(sessionColumns)
          .eq('user_id', userId)
          .order('completed_at', ascending: false)
          .limit(50);

      return response
          .map((row) => QuizSessionRecord.fromMap(row as Map<String, dynamic>))
          .toList();
    } catch (e) {
      debugPrint('Supabase fetchSessionHistory hatası: $e');
      return const [];
    }
  }

  /// Giriş yapmış kullanıcının buluttaki çalışma planı görevlerini çeker.
  Future<List<StudyTask>> fetchStudyTasks() async {
    final client = SupabaseConfig.clientOrNull;
    final userId = client?.auth.currentUser?.id;
    if (client == null || userId == null) return const [];

    final bundle = _activeBundle;
    if (bundle != null) {
      return bundle.studyTasks.map(StudyTask.fromMap).toList();
    }

    try {
      final List<dynamic> response = await client
          .from('study_tasks')
          .select(studyTaskColumns)
          .eq('user_id', userId)
          .order('created_at', ascending: true);

      return response
          .map((row) => StudyTask.fromMap(row as Map<String, dynamic>))
          .toList();
    } catch (e) {
      debugPrint('Supabase fetchStudyTasks hatası: $e');
      return const [];
    }
  }

  /// Yeni çalışma görevini Supabase `public.study_tasks` tablosuna ekler.
  Future<void> insertStudyTask(StudyTask task) async {
    final client = SupabaseConfig.clientOrNull;
    final userId = client?.auth.currentUser?.id;
    if (client == null || userId == null) return;

    try {
      await client.from('study_tasks').insert(task.toMap(userId));
    } catch (e) {
      debugPrint('Supabase insertStudyTask hatası: $e');
    }
  }

  /// Çalışma görevinin tamamlanma durumunu günceller.
  Future<void> updateStudyTaskCompletion({
    required String title,
    required bool isCompleted,
  }) async {
    final client = SupabaseConfig.clientOrNull;
    final userId = client?.auth.currentUser?.id;
    if (client == null || userId == null) return;

    try {
      await client
          .from('study_tasks')
          .update({'is_completed': isCompleted})
          .eq('user_id', userId)
          .eq('title', title);
    } catch (e) {
      debugPrint('Supabase updateStudyTaskCompletion hatası: $e');
    }
  }

  /// Başlığına göre görevi siler.
  Future<void> deleteStudyTaskByTitle(String title) async {
    final client = SupabaseConfig.clientOrNull;
    final userId = client?.auth.currentUser?.id;
    if (client == null || userId == null) return;

    try {
      await client
          .from('study_tasks')
          .delete()
          .eq('user_id', userId)
          .eq('title', title);
    } catch (e) {
      debugPrint('Supabase deleteStudyTaskByTitle hatası: $e');
    }
  }

  /// Çalışma planının gün, kilit ve görev tamamlanma durumunu (snapshot)
  /// Supabase üzerinde yalnızca `public.profiles.planner_state` kolonuna senkronize eder.
  ///
  /// Not (`TASK-186`): JWT/oturum boyutunu şişirmemek için Auth `user_metadata`
  /// içine artık yazılmaz.
  /// Web/Angular Benzetmesi: Backend'e state senkronizasyonu isteği gönderme.
  Future<void> syncPlannerSnapshot(PlannerSyncSnapshot snapshot) async {
    final client = SupabaseConfig.clientOrNull;
    final user = client?.auth.currentUser;
    if (client == null || user == null) return;

    final payload = snapshot.toJson();

    // public.profiles tablosu (tekil kalıcı veritabanı JSONB kaydı)
    try {
      await client
          .from('profiles')
          .update({
            'planner_state': payload,
            'updated_at': DateTime.now().toIso8601String(),
          })
          .eq('id', user.id);
    } catch (e) {
      debugPrint('Supabase profiles planner_state hatası: $e');
    }
  }

  /// Kullanıcının bulutta kayıtlı çalışma planı durumunu (snapshot)
  /// yalnızca `public.profiles.planner_state` üzerinden çeker (`TASK-186`).
  Future<PlannerSyncSnapshot?> fetchPlannerSnapshot() async {
    final client = SupabaseConfig.clientOrNull;
    final user = client?.auth.currentUser;
    if (client == null || user == null) return null;

    PlannerSyncSnapshot? profileSnapshot;
    try {
      final profile = await fetchUserProfile();
      final rawProfileState = profile?['planner_state'];
      if (rawProfileState is Map && rawProfileState.isNotEmpty) {
        final profileMap = Map<String, dynamic>.from(rawProfileState);
        if (profileMap.containsKey('cycle_day') ||
            profileMap.containsKey('cycleDay') ||
            profileMap.containsKey('max_unlocked_day') ||
            profileMap.containsKey('completed_task_ids')) {
          profileSnapshot = PlannerSyncSnapshot.fromJson(profileMap);
        }
      }
    } catch (e) {
      debugPrint('Profile planner_state parse hatası: $e');
    }

    return profileSnapshot;
  }

  /// Çözülen konu bazlı başarı matrisini `public.user_topic_mastery` tablosuna kaydeder/günceller (upsert).
  Future<void> upsertTopicMastery({
    required String lesson,
    required String topic,
    required int totalSolved,
    required int totalCorrect,
    required int totalTimeSeconds,
    String examScope = 'lisans_gk',
  }) async {
    final client = SupabaseConfig.clientOrNull;
    final userId = client?.auth.currentUser?.id;
    if (client == null || userId == null) return;

    final masteryPercent = totalSolved == 0
        ? 0
        : ((totalCorrect / totalSolved) * 100).round();
    final nowIso = DateTime.now().toIso8601String();
    final scopedPayload = <String, dynamic>{
      'user_id': userId,
      'exam_scope': examScope,
      'lesson': lesson,
      'topic': topic,
      'total_solved': totalSolved,
      'total_correct': totalCorrect,
      'total_time_seconds': totalTimeSeconds,
      'mastery_percent': masteryPercent,
      'last_studied_at': nowIso,
    };

    try {
      await client
          .from('user_topic_mastery')
          .upsert(scopedPayload, onConflict: 'user_id,exam_scope,lesson,topic');
    } catch (e) {
      final err = e.toString().toLowerCase();
      if (err.contains('exam_scope') ||
          err.contains('constraint') ||
          err.contains('conflict') ||
          err.contains('42p10') ||
          err.contains('42703') ||
          err.contains('pgrst204')) {
        try {
          final legacyPayload = Map<String, dynamic>.from(scopedPayload)
            ..remove('exam_scope');
          await client
              .from('user_topic_mastery')
              .upsert(legacyPayload, onConflict: 'user_id,lesson,topic');
          return;
        } catch (fallbackErr) {
          debugPrint(
            'Supabase upsertTopicMastery fallback hatası: $fallbackErr',
          );
          return;
        }
      }
      debugPrint('Supabase upsertTopicMastery hatası: $e');
    }
  }

  /// Yanlış defterindeki bir soru doğru çözüldüğünde
  /// Supabase `public.question_attempt_logs` tablosunda `is_resolved_in_mistakes = true` yapar.
  Future<void> markMistakeResolved({required String questionText}) async {
    final client = SupabaseConfig.clientOrNull;
    final userId = client?.auth.currentUser?.id;
    if (client == null || userId == null) return;

    try {
      await client
          .from('question_attempt_logs')
          .update({'is_resolved_in_mistakes': true})
          .eq('user_id', userId)
          .eq('question_text', questionText);
    } catch (e) {
      debugPrint('Supabase markMistakeResolved hatası: $e');
    }
  }

  /// Giriş yapmış kullanıcının konu bazlı ustalık matrisini çeker.
  Future<List<Map<String, dynamic>>> fetchTopicMastery() async {
    final client = SupabaseConfig.clientOrNull;
    final userId = client?.auth.currentUser?.id;
    if (client == null || userId == null) return const [];

    final bundle = _activeBundle;
    if (bundle != null) return bundle.mastery;

    try {
      final List<dynamic> response = await client
          .from('user_topic_mastery')
          .select(topicMasteryColumns)
          .eq('user_id', userId);
      return response.cast<Map<String, dynamic>>();
    } catch (e) {
      debugPrint('Supabase fetchTopicMastery hatası: $e');
      return const [];
    }
  }

  /// Yanlış defterindeki sorunun Leitner (`review_box`, `next_review_at`,
  /// `box4_streak`) ve çözüm durumunu bulutta günceller.
  Future<void> syncMistakeReviewState({
    required String questionText,
    required int reviewBox,
    required DateTime nextReviewAt,
    required int box4Streak,
    bool isResolved = false,
  }) async {
    final client = SupabaseConfig.clientOrNull;
    final userId = client?.auth.currentUser?.id;
    if (client == null || userId == null) return;

    try {
      await client
          .from('question_attempt_logs')
          .update({
            'review_box': reviewBox,
            'next_review_at': nextReviewAt.toIso8601String(),
            'box4_streak': box4Streak,
            'is_resolved_in_mistakes': isResolved,
          })
          .eq('user_id', userId)
          .eq('question_text', questionText);
    } catch (e) {
      debugPrint('Supabase syncMistakeReviewState (eski şema fallback): $e');
      if (isResolved) {
        await markMistakeResolved(questionText: questionText);
      }
    }
  }

  /// Hap bilgi kartının Leitner tekrar durumunu `public.user_flashcard_reviews`
  /// tablosuna kaydeder (`TASK-158`).
  Future<void> upsertFlashcardReview(FlashcardReviewProgress progress) async {
    final client = SupabaseConfig.clientOrNull;
    final userId = client?.auth.currentUser?.id;
    if (client == null || userId == null) return;

    try {
      await client.from('user_flashcard_reviews').upsert({
        'user_id': userId,
        'exam_scope': progress.examScope,
        'card_id': progress.cardId,
        'review_box': progress.reviewBox,
        'next_review_at': progress.nextReviewAt.toIso8601String(),
        if (progress.lastReviewedAt != null)
          'last_reviewed_at': progress.lastReviewedAt!.toIso8601String(),
        'box4_streak': progress.box4ConsecutiveCorrect,
        'is_graduated': progress.isGraduated,
      }, onConflict: 'user_id,exam_scope,card_id');
    } catch (e) {
      debugPrint('Supabase upsertFlashcardReview hatası: $e');
    }
  }

  /// Seçili sınav kapsamındaki bilgi kartı Leitner ilerlemelerini buluttan çeker.
  Future<List<FlashcardReviewProgress>> fetchFlashcardReviews({
    required String examScope,
  }) async {
    final client = SupabaseConfig.clientOrNull;
    final userId = client?.auth.currentUser?.id;
    if (client == null || userId == null) return const [];

    final bundle = _activeBundle;
    if (bundle != null &&
        _equivalentScopes(bundle.scope).contains(examScope.trim())) {
      return bundle.flashcardReviews
          .where((row) => (row['card_id'] ?? '').toString().isNotEmpty)
          .map(
            (row) => FlashcardReviewProgress.fromJson({
              ...row,
              'box4_consecutive_correct': row['box4_streak'],
            }),
          )
          .toList();
    }

    try {
      final List<dynamic> response = await client
          .from('user_flashcard_reviews')
          .select(
            'card_id, exam_scope, review_box, next_review_at, last_reviewed_at, box4_streak, is_graduated',
          )
          .eq('user_id', userId)
          .eq('exam_scope', examScope);

      return response.whereType<Map<String, dynamic>>().map((row) {
        return FlashcardReviewProgress.fromJson({
          ...row,
          'box4_consecutive_correct': row['box4_streak'],
        });
      }).toList();
    } catch (e) {
      debugPrint('Supabase fetchFlashcardReviews hatası: $e');
      return const [];
    }
  }

  /// Konu anlatımı bölüm ilerlemesini `public.user_topic_lesson_progress`
  /// tablosuna kaydeder (`TASK-168`).
  Future<void> upsertTopicLessonProgress(
    TopicLessonUnitProgress progress,
  ) async {
    final client = SupabaseConfig.clientOrNull;
    final userId = client?.auth.currentUser?.id;
    if (client == null || userId == null) return;

    try {
      await client
          .from('user_topic_lesson_progress')
          .upsert(
            progress.toSupabaseRow(userId),
            onConflict: 'user_id,unit_id',
          );
    } catch (e) {
      debugPrint('Supabase upsertTopicLessonProgress hatası: $e');
    }
  }

  /// Giriş yapmış kullanıcının tüm konu anlatımı ilerlemelerini buluttan çeker (`TASK-168`).
  Future<List<TopicLessonUnitProgress>> fetchTopicLessonProgress() async {
    final client = SupabaseConfig.clientOrNull;
    final userId = client?.auth.currentUser?.id;
    if (client == null || userId == null) return const [];

    final bundle = _activeBundle;
    if (bundle != null) {
      return bundle.topicLessonProgress
          .map(TopicLessonUnitProgress.fromJson)
          .where((e) => e.unitId.isNotEmpty)
          .toList();
    }

    try {
      final List<dynamic> response = await client
          .from('user_topic_lesson_progress')
          .select('unit_id, exam_scope, completed_at, last_opened_at')
          .eq('user_id', userId);

      return response
          .whereType<Map<String, dynamic>>()
          .map(TopicLessonUnitProgress.fromJson)
          .where((e) => e.unitId.isNotEmpty)
          .toList();
    } catch (e) {
      debugPrint('Supabase fetchTopicLessonProgress hatası: $e');
      return const [];
    }
  }

  /// B Grubu eşdeğer kapsamları (`lisans_gk` ≡ `lisans_gygk`).
  static Set<String> _equivalentScopes(String scope) {
    final trimmed = scope.trim();
    for (final level in const ['lisans', 'onlisans', 'ortaogretim']) {
      if (trimmed == '${level}_gk' || trimmed == '${level}_gygk') {
        return {'${level}_gk', '${level}_gygk'};
      }
    }
    return {trimmed};
  }

  @visibleForTesting
  static const String mistakeColumns =
      'question_id, exam_scope, lesson, topic, last_selected_answer, '
      'review_box, next_review_at, box4_streak, wrong_count, last_wrong_at, '
      'updated_at';

  /// Yanlış defterini `user_mistakes` tablosundan çeker (`TASK-189`).
  ///
  /// Açılış paketi etkinse paketten okur. Dönüş: `open` (açık yanlışlar) ve
  /// `resolved` (son 30 günde çözülenler) listeleri; tablo yoksa (migration 19
  /// çalıştırılmadıysa) veya ağ hatasında `null` → çağıran eski log yoluna düşer.
  Future<
    ({List<Map<String, dynamic>> open, List<Map<String, dynamic>> resolved})?
  >
  fetchMistakeSnapshot({String? examScope}) async {
    final client = SupabaseConfig.clientOrNull;
    final userId = client?.auth.currentUser?.id;
    if (client == null || userId == null) return null;

    final bundle = _activeBundle;
    if (bundle != null && bundle.has('mistakes')) {
      return (open: bundle.openMistakes, resolved: bundle.resolvedMistakes);
    }

    try {
      var openQuery = client
          .from('user_mistakes')
          .select(mistakeColumns)
          .eq('user_id', userId)
          .isFilter('resolved_at', null);
      var resolvedQuery = client
          .from('user_mistakes')
          .select('question_id, exam_scope, resolved_at')
          .eq('user_id', userId)
          .gt(
            'resolved_at',
            DateTime.now()
                .toUtc()
                .subtract(const Duration(days: 30))
                .toIso8601String(),
          );
      if (examScope != null && examScope.trim().isNotEmpty) {
        final scopes = _equivalentScopes(examScope).toList();
        openQuery = openQuery.inFilter('exam_scope', scopes);
        resolvedQuery = resolvedQuery.inFilter('exam_scope', scopes);
      }
      final results = await Future.wait([
        openQuery.order('last_wrong_at', ascending: false).limit(300),
        resolvedQuery.limit(500),
      ]);
      return (
        open: results[0].cast<Map<String, dynamic>>(),
        resolved: results[1].cast<Map<String, dynamic>>(),
      );
    } catch (e) {
      debugPrint('Supabase fetchMistakeSnapshot (user_mistakes) hatası: $e');
      return null;
    }
  }

  /// Yanlış defterindeki bir sorunun Leitner durumunu `user_mistakes` tablosuna
  /// soru kimliğiyle yazar (`TASK-189`). İşlem kalıcı kuyruğa girer; aynı soru
  /// için bekleyen eski durum varsa yalnızca en sonuncusu gönderilir.
  ///
  /// `wrong_count` gönderilmez: yanlış sayısını `record_quiz_result` RPC'si artırır.
  /// [legacyQuestionText] tablo yoksa eski log güncellemesi için kullanılır.
  Future<void> upsertMistakeState({
    required String questionId,
    required String examScope,
    required String lesson,
    required String topic,
    required int reviewBox,
    required DateTime nextReviewAt,
    required int box4Streak,
    DateTime? resolvedAt,
    bool isNewWrong = false,
    String? legacyQuestionText,
  }) async {
    final client = SupabaseConfig.clientOrNull;
    final userId = client?.auth.currentUser?.id;
    final qid = questionId.trim();
    if (client == null || userId == null || qid.isEmpty) return;

    final payload = <String, dynamic>{
      'question_id': qid,
      'exam_scope': examScope,
      'lesson': lesson.isEmpty ? 'Genel' : lesson,
      'topic': topic.isEmpty ? 'Genel' : topic,
      'review_box': reviewBox,
      'next_review_at': nextReviewAt.toUtc().toIso8601String(),
      'box4_streak': box4Streak,
      'resolved_at': resolvedAt?.toUtc().toIso8601String(),
      if (isNewWrong) 'last_wrong_at': DateTime.now().toUtc().toIso8601String(),
      'legacy_question_text': ?legacyQuestionText,
    };
    final queued = await SyncOutbox.instance.enqueue(
      outboxUpsertMistake,
      payload,
      dedupeKey: 'mistake:$qid',
    );
    if (queued) unawaited(SyncOutbox.instance.flush());
  }

  /// Giriş yapmış kullanıcının çözülmemiş yanlış soru kayıtlarını çeker.
  Future<List<Map<String, dynamic>>> fetchUnresolvedMistakes() async {
    final client = SupabaseConfig.clientOrNull;
    final userId = client?.auth.currentUser?.id;
    if (client == null || userId == null) return const [];

    try {
      final List<dynamic> response = await client
          .from('question_attempt_logs')
          .select(
            'question_id, question_text, lesson, topic, exam_scope, review_box, next_review_at, box4_streak',
          )
          .eq('user_id', userId)
          .eq('is_correct', false)
          .eq('is_resolved_in_mistakes', false)
          .order('attempted_at', ascending: false)
          .limit(100);

      return response.cast<Map<String, dynamic>>();
    } catch (_) {
      try {
        final List<dynamic> response = await client
            .from('question_attempt_logs')
            .select('question_id, question_text, lesson, topic')
            .eq('user_id', userId)
            .eq('is_correct', false)
            .eq('is_resolved_in_mistakes', false)
            .order('attempted_at', ascending: false)
            .limit(100);

        return response.cast<Map<String, dynamic>>();
      } catch (e) {
        debugPrint('Supabase fetchUnresolvedMistakes hatası: $e');
        return const [];
      }
    }
  }

  /// Kullanıcının hedef sınavını, çok boyutlu sınav seçimini, çalışma temposunu
  /// ve tercihlerini buluta senkronize eder.
  Future<void> syncUserPreferences({
    String? targetExam,
    Map<String, dynamic>? examSelection,
    String? subExamBranch,
    bool clearSubExamBranch = false,
    bool? ekpssHealthDataConsent,
    String? ekpssHealthDataConsentAt,
    String? studyPace,
    int? targetKpssScore,
    String? focusLesson,
    bool? hasActiveStudyProgram,
    bool? hasCompletedOnboarding,
    int? dailyFreeQuestionLimit,
    String? dailyQuotaDate,
    String? defaultQuizMode,
    String? quizFontSize,
  }) async {
    final client = SupabaseConfig.clientOrNull;
    final user = client?.auth.currentUser;
    if (client == null || user == null) return;

    final prefMap = <String, dynamic>{};
    if (targetExam != null) prefMap['target_exam'] = targetExam;
    if (examSelection != null) prefMap['exam_selection'] = examSelection;
    if (clearSubExamBranch) {
      prefMap['sub_exam_branch'] = null;
    } else if (subExamBranch != null) {
      prefMap['sub_exam_branch'] = subExamBranch;
    }
    if (ekpssHealthDataConsent != null) {
      prefMap['ekpss_health_data_consent'] = ekpssHealthDataConsent;
      prefMap['ekpss_health_data_consent_at'] = ekpssHealthDataConsent
          ? ekpssHealthDataConsentAt
          : null;
    }
    if (studyPace != null) prefMap['study_pace'] = studyPace;
    if (targetKpssScore != null) prefMap['target_kpss_score'] = targetKpssScore;
    if (focusLesson != null) prefMap['focus_lesson'] = focusLesson;
    if (hasActiveStudyProgram != null) {
      prefMap['has_active_study_program'] = hasActiveStudyProgram;
    }
    if (hasCompletedOnboarding != null) {
      prefMap['has_completed_onboarding'] = hasCompletedOnboarding;
    }
    if (dailyFreeQuestionLimit != null) {
      prefMap['daily_free_limit'] = dailyFreeQuestionLimit;
    }
    if (dailyQuotaDate != null) {
      prefMap['daily_quota_date'] = dailyQuotaDate;
    }
    // Web ile ortak tercihler (yalnızca user_metadata; profiles kolonu yok).
    if (defaultQuizMode != null) prefMap['default_quiz_mode'] = defaultQuizMode;
    if (quizFontSize != null) {
      prefMap['quiz_font_size'] = quizFontSize;
      prefMap['high_readability_mode'] = quizFontSize == 'large';
    }

    if (prefMap.isEmpty) return;

    // 1. Supabase Auth user_metadata'ya yaz (her zaman garantili ve anında erişilebilir)
    try {
      await client.auth.updateUser(UserAttributes(data: prefMap));
    } catch (e) {
      debugPrint('Supabase updateUser metadata hatası: $e');
    }

    // 2. profiles tablosuna güncelleme dene (var olan kolonlar için)
    final profilePayload = Map<String, dynamic>.from(prefMap)
      ..remove('has_completed_onboarding')
      ..remove('daily_quota_date')
      ..remove('default_quiz_mode')
      ..remove('quiz_font_size')
      ..remove('high_readability_mode')
      ..remove('ekpss_health_data_consent')
      ..remove('ekpss_health_data_consent_at');
    if (dailyQuotaDate != null) {
      profilePayload['last_study_date'] = dailyQuotaDate;
    }
    if (profilePayload.isEmpty) return;

    try {
      await client.from('profiles').update(profilePayload).eq('id', user.id);
    } catch (e) {
      if (e.toString().contains('exam_selection')) {
        try {
          profilePayload.remove('exam_selection');
          if (profilePayload.isNotEmpty) {
            await client
                .from('profiles')
                .update(profilePayload)
                .eq('id', user.id);
          }
          return;
        } catch (_) {}
      }
      debugPrint('Supabase syncUserPreferences profiles hatası: $e');
    }
  }

  /// Kullanıcının buluttaki tercihlerini okur.
  Future<Map<String, dynamic>?> fetchUserPreferences() async {
    final client = SupabaseConfig.clientOrNull;
    final user = client?.auth.currentUser;
    if (client == null || user == null) return null;

    final result = <String, dynamic>{};
    final meta = user.userMetadata ?? const <String, dynamic>{};

    // 1. Önce user_metadata'dan al (eski planner_state kalıntısı varsa temizle; plan yalnızca profiles'tan gelir)
    if (meta.isNotEmpty) {
      result.addAll(meta);
      result.remove('planner_state');
    }

    // 2. profiles tablosundan da al
    Map<String, dynamic>? profile;
    try {
      profile = await fetchUserProfile();
      if (profile != null) {
        if (profile['target_exam'] != null) {
          result['target_exam'] = profile['target_exam'];
        }
        final profileExamSelection = profile['exam_selection'];
        if (profileExamSelection is Map && profileExamSelection.isNotEmpty) {
          result['exam_selection'] = profileExamSelection;
        }
        if (profile['study_pace'] != null) {
          result['study_pace'] = profile['study_pace'];
        }
        if (profile['target_kpss_score'] != null) {
          result['target_kpss_score'] = profile['target_kpss_score'];
        }
        if (profile['focus_lesson'] != null) {
          result['focus_lesson'] = profile['focus_lesson'];
        }
        if (profile['has_active_study_program'] != null) {
          result['has_active_study_program'] =
              profile['has_active_study_program'];
        }
        if (profile['is_pro'] != null) {
          result['is_pro'] = profile['is_pro'];
        }
        if (profile['daily_goal_questions'] != null) {
          result['daily_goal_questions'] = profile['daily_goal_questions'];
        }
        final profilePlanner = profile['planner_state'];
        if (profilePlanner is Map && profilePlanner.isNotEmpty) {
          result['planner_state'] = profilePlanner;
        }
        if (profile['daily_free_limit'] != null) {
          result['daily_free_limit'] = profile['daily_free_limit'];
        }
      }
    } catch (_) {}

    final resolvedLimit =
        profile?['daily_free_limit'] ?? meta['daily_free_limit'];
    if (resolvedLimit != null) {
      result['dailyFreeQuestionLimit'] = (resolvedLimit as num).toInt();
      result['daily_free_limit'] = (resolvedLimit).toInt();
    }
    final resolvedQuotaDate =
        meta['daily_quota_date']?.toString() ??
        profile?['last_study_date']?.toString();
    if (resolvedQuotaDate != null && resolvedQuotaDate.isNotEmpty) {
      final dateOnly = resolvedQuotaDate.length >= 10
          ? resolvedQuotaDate.substring(0, 10)
          : resolvedQuotaDate;
      result['dailyQuotaDate'] = dateOnly;
      result['daily_quota_date'] = dateOnly;
    }

    final rawPlanner = result['planner_state'];
    final hasNonEmptyPlanner = rawPlanner is Map && rawPlanner.isNotEmpty;
    if (!hasNonEmptyPlanner) {
      result.remove('planner_state');
    }

    // Yalnızca gerçek anlamda program kurmuş, dolu plan snapshot'ı olan veya
    // metadata'da açıkça onboarding tamamlamış kullanıcılar kurulum yapmış sayılır.
    // SQL varsayılan target_exam='lisans' veya boş '{}' planner_state sayılmaz.
    if (meta['has_completed_onboarding'] == true ||
        result['has_active_study_program'] == true ||
        hasNonEmptyPlanner) {
      result['has_completed_onboarding'] = true;
    } else {
      result['has_completed_onboarding'] = false;
    }

    return result.isEmpty ? null : result;
  }

  /// Haftalık liderlik tablosunu Supabase `get_weekly_leaderboard` RPC fonksiyonu üzerinden çeker.
  ///
  /// Offline veya hata durumunda yüksek motivasyonlu varsayılan aday listesi döner.
  Future<List<LeaderboardEntry>> fetchLeaderboard({String? examFamily}) async {
    final client = SupabaseConfig.clientOrNull;
    if (client != null) {
      dynamic response;
      if (examFamily != null && examFamily.trim().isNotEmpty) {
        try {
          response = await client.rpc(
            'get_weekly_leaderboard',
            params: {'p_exam_family': examFamily.trim()},
          );
        } catch (e) {
          debugPrint(
            'Supabase scoped fetchLeaderboard RPC fallback çalışıyor: $e',
          );
        }
      }

      if (response == null) {
        try {
          response = await client.rpc('get_weekly_leaderboard');
        } catch (e) {
          debugPrint('Supabase fetchLeaderboard RPC hatası: $e');
        }
      }

      if (response is List && response.isNotEmpty) {
        return response.map((row) {
          final map = row as Map<String, dynamic>;
          return LeaderboardEntry(
            displayName: (map['display_name'] as String?) ?? 'Memur Adayı',
            totalXp: (map['total_xp'] as num?)?.toInt() ?? 0,
            leagueTier: (map['league_tier'] as String?) ?? 'Bronz Lig',
          );
        }).toList();
      }
    }

    // Offline / Demo yedek adaylar
    return const [
      LeaderboardEntry(
        displayName: 'Zeynep K. (90+ Hedef)',
        totalXp: 640,
        leagueTier: 'Altın Lig',
      ),
      LeaderboardEntry(
        displayName: 'Burak T. (Merkez Kadro)',
        totalXp: 420,
        leagueTier: 'Gümüş Lig',
      ),
      LeaderboardEntry(
        displayName: 'Elif A. (A Grubu)',
        totalXp: 285,
        leagueTier: 'Gümüş Lig',
      ),
      LeaderboardEntry(
        displayName: 'Mert D. (Memur Adayı)',
        totalXp: 140,
        leagueTier: 'Bronz Lig',
      ),
    ];
  }
}

/// Haftalık Lig sıralamasındaki bir adayın özet bilgisi.
class LeaderboardEntry {
  final String displayName;
  final int totalXp;
  final String leagueTier;

  const LeaderboardEntry({
    required this.displayName,
    required this.totalXp,
    required this.leagueTier,
  });
}
