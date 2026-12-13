import 'dart:async';

import 'package:sinavist/core/services/local_storage_service.dart';
import 'package:sinavist/core/utils/leitner_scheduler.dart';
import 'package:sinavist/features/mistakes/data/mistake_sync_rules.dart';
import 'package:sinavist/features/mistakes/data/models/mistake_review_entry.dart';
import 'package:sinavist/features/quiz/data/models/question.dart';
import 'package:sinavist/features/quiz/data/question_repository.dart';
import 'package:sinavist/features/stats/data/cloud_sync_repository.dart';

/// Testlerde yanlış çözülen soruları Leitner (`1·3·7·14 gün`) kutu durumlarıyla
/// bellekte, yerel depoda ([LocalStorageService]) ve Supabase'de yöneten repository.
///
/// Angular'daki `@Injectable({ providedIn: 'root' })` singleton servis yapısının
/// saf Dart karşılığıdır.
class MistakeRepository {
  static final List<MistakeReviewEntry> _entries = [];
  static final LocalStorageService _storage = LocalStorageService();
  static const CloudSyncRepository _cloudSync = CloudSyncRepository();

  const MistakeRepository();

  /// Yanlış defterindeki soruların değiştirilemez (unmodifiable) listesini döner.
  List<Question> getMistakes() =>
      List.unmodifiable(_entries.map((entry) => entry.question));

  static Set<String> _equivalentScopesFor(String examScope) {
    final trimmed = examScope.trim();
    if (trimmed.isEmpty) return const {};
    for (final level in const ['lisans', 'onlisans', 'ortaogretim']) {
      if (trimmed == '${level}_gk' || trimmed == '${level}_gygk') {
        return {'${level}_gk', '${level}_gygk'};
      }
    }
    return {trimmed};
  }

  /// Leitner kutu ve vade meta verilerini içeren tüm yanlış defteri kayıtlarını döner.
  List<MistakeReviewEntry> getReviewEntries({String? examScope}) {
    if (examScope == null) {
      return List.unmodifiable(_entries);
    }
    final accepted = _equivalentScopesFor(examScope);
    final source = _entries.where(
      (e) =>
          accepted.contains(e.examScope) ||
          e.question.examScopes.any(accepted.contains),
    );
    return List.unmodifiable(source);
  }

  /// Vadesi gelmiş ("Bugün Tekrar Edilecek") kayıtları en acilden başa sıralı döner.
  List<MistakeReviewEntry> getDueEntries({String? examScope, DateTime? now}) {
    final reference = now ?? DateTime.now();
    final due =
        getReviewEntries(examScope: examScope)
            .where((entry) => entry.isDue(now: reference))
            .toList()
          ..sort((a, b) {
            final dateOrder = a.nextReviewAt.compareTo(b.nextReviewAt);
            if (dateOrder != 0) return dateOrder;
            return a.reviewBox.compareTo(b.reviewBox);
          });
    return List.unmodifiable(due);
  }

  /// Vadesi gelmiş yanlış soruların yalnızca [Question] listesini döner.
  List<Question> getDueMistakes({String? examScope, DateTime? now}) =>
      List.unmodifiable(
        getDueEntries(examScope: examScope, now: now).map((e) => e.question),
      );

  /// Belirli bir soru ID'si için varsa aktif Leitner kaydını döner.
  MistakeReviewEntry? entryFor(String questionId) {
    for (final entry in _entries) {
      if (entry.question.id == questionId) return entry;
    }
    return null;
  }

  /// Kaydın Leitner durumunu buluta (`user_mistakes`, soru kimliğiyle) yazar.
  ///
  /// Eskiden soru metniyle `question_attempt_logs` güncelleniyordu; aynı metinli
  /// sorular karışıyor ve cihazlar arası Leitner kayboluyordu (`TASK-189`).
  void _pushState(
    MistakeReviewEntry entry, {
    DateTime? resolvedAt,
    bool isNewWrong = false,
  }) {
    unawaited(
      _cloudSync.upsertMistakeState(
        questionId: entry.question.id,
        examScope: entry.examScope,
        lesson: entry.question.lesson,
        topic: entry.question.topic,
        reviewBox: entry.reviewBox,
        nextReviewAt: entry.nextReviewAt,
        box4Streak: entry.box4ConsecutiveCorrect,
        resolvedAt: resolvedAt,
        isNewWrong: isNewWrong,
        legacyQuestionText: entry.question.text,
      ),
    );
  }

  /// Yanlış çözülen bir soruyu deftere ekler (zaten varsa Kutu 1'e geri düşürür).
  void addMistake(
    Question question, {
    String examScope = 'lisans_gk',
    DateTime? now,
  }) {
    final effectiveNow = now ?? DateTime.now();
    final existingIdx = _entries.indexWhere(
      (entry) => entry.question.id == question.id,
    );

    if (existingIdx == -1) {
      final entry = MistakeReviewEntry.initial(
        question: question,
        examScope: examScope,
        now: effectiveNow,
      );
      _entries.add(entry);
      unawaited(_storage.saveMistakeEntries(_entries));
      _pushState(entry, isNewWrong: true);
      return;
    }

    final existing = _entries[existingIdx];
    final transition = LeitnerScheduler.advance(
      currentBox: existing.reviewBox,
      currentBox4Streak: existing.box4ConsecutiveCorrect,
      isCorrect: false,
      now: effectiveNow,
    );
    final updated = existing.copyWith(
      question: question,
      reviewBox: transition.reviewBox,
      nextReviewAt: transition.nextReviewAt,
      lastReviewedAt: transition.lastReviewedAt,
      box4ConsecutiveCorrect: transition.box4ConsecutiveCorrect,
      updatedAt: effectiveNow,
    );
    _entries[existingIdx] = updated;
    unawaited(_storage.saveMistakeEntries(_entries));
    _pushState(updated, isNewWrong: true);
  }

  /// Soru tekrar çözüldüğünde Leitner kutusunu (`1·3·7·14 gün`) ilerletir veya
  /// yanlışta Kutu 1'e düşürür; Kutu 4'te 2 doğru tamamlanınca mezun eder.
  LeitnerTransition? recordReviewOutcome(
    String questionId, {
    required bool isCorrect,
    String examScope = 'lisans_gk',
    DateTime? now,
    Question? fallbackQuestion,
  }) {
    final effectiveNow = now ?? DateTime.now();
    final idx = _entries.indexWhere((entry) => entry.question.id == questionId);
    if (idx == -1) {
      if (!isCorrect && fallbackQuestion != null) {
        addMistake(fallbackQuestion, examScope: examScope, now: effectiveNow);
      }
      return null;
    }

    final existing = _entries[idx];
    final transition = LeitnerScheduler.advance(
      currentBox: existing.reviewBox,
      currentBox4Streak: existing.box4ConsecutiveCorrect,
      isCorrect: isCorrect,
      now: effectiveNow,
    );

    final updated = existing.copyWith(
      reviewBox: transition.reviewBox,
      nextReviewAt: transition.nextReviewAt,
      lastReviewedAt: transition.lastReviewedAt,
      box4ConsecutiveCorrect: transition.box4ConsecutiveCorrect,
      updatedAt: effectiveNow,
    );

    if (transition.isGraduated) {
      _entries.removeAt(idx);
      unawaited(_storage.saveMistakeEntries(_entries));
      _pushState(updated, resolvedAt: effectiveNow);
      return transition;
    }

    _entries[idx] = updated;
    unawaited(_storage.saveMistakeEntries(_entries));
    _pushState(updated, isNewWrong: !isCorrect);
    return transition;
  }

  /// Kullanıcı çöp kutusu ikonuyla manuel sildiğinde soruyu kalıcı olarak çıkarır
  /// ve bulutta çözüldü (`resolved_at`) olarak işaretler.
  void removeMistake(String questionId) {
    MistakeReviewEntry? resolvedEntry;
    for (final entry in _entries) {
      if (entry.question.id == questionId) {
        resolvedEntry = entry;
        break;
      }
    }

    _entries.removeWhere((entry) => entry.question.id == questionId);
    unawaited(_storage.saveMistakeEntries(_entries));

    if (resolvedEntry != null) {
      _pushState(resolvedEntry, resolvedAt: DateTime.now());
    }
  }

  /// Yerel depodan kaydedilmiş Leitner yanlış defteri kayıtlarını yükler.
  Future<void> loadFromStorage() async {
    final saved = await _storage.loadMistakeEntries();
    if (saved.isNotEmpty) {
      _entries
        ..clear()
        ..addAll(saved);
    }
  }

  /// Misafir aktarımı (`import_guest_progress`) için yerel yanlışları sunucu
  /// biçiminde döner (`TASK-189`).
  List<Map<String, dynamic>> exportForGuestImport() {
    return _entries.map((e) {
      final changed = e.updatedAt ?? e.lastReviewedAt ?? e.nextReviewAt;
      return <String, dynamic>{
        'question_id': e.question.id,
        'exam_scope': e.examScope,
        'lesson': e.question.lesson,
        'topic': e.question.topic,
        'review_box': e.reviewBox,
        'next_review_at': e.nextReviewAt.toUtc().toIso8601String(),
        'box4_streak': e.box4ConsecutiveCorrect,
        'wrong_count': 1,
        'last_wrong_at': changed.toUtc().toIso8601String(),
      };
    }).toList();
  }

  /// Buluttaki yanlış defterini yerel defterle birleştirir (`TASK-189`).
  ///
  /// Önce `user_mistakes` (açılış paketi veya tablo) denenir: açık kayıtlarda
  /// daha yeni olan taraf kazanır, başka cihazda çözülenler yerelden düşer
  /// (`MistakeSyncRules`, `docs/parity_fixtures/sync_bundle.json`). Eksik sorular
  /// [QuestionRepository.fetchQuestionsByIds] ile nokta atışı çekilir.
  /// Tablo yoksa eski `question_attempt_logs` yoluna düşer.
  Future<void> hydrateFromCloud([
    QuestionRepository questionRepository = const QuestionRepository(),
    CloudSyncRepository? cloudSync,
  ]) async {
    final syncRepo = cloudSync ?? _cloudSync;
    final snapshot = await syncRepo.fetchMistakeSnapshot();
    if (snapshot == null) {
      await _hydrateFromLegacyLogs(questionRepository, syncRepo);
      return;
    }

    var changed = false;
    DateTime? parse(Object? raw) =>
        raw is String ? DateTime.tryParse(raw) : null;

    // 1) Başka cihazda çözülenleri yerelden düşür
    for (final row in snapshot.resolved) {
      final qid = row['question_id']?.toString().trim() ?? '';
      final resolvedAt = parse(row['resolved_at']);
      if (qid.isEmpty || resolvedAt == null) continue;
      final before = _entries.length;
      _entries.removeWhere(
        (e) =>
            e.question.id == qid &&
            MistakeSyncRules.shouldRemoveResolved(
              localChangedAt: e.updatedAt ?? e.lastReviewedAt,
              resolvedAt: resolvedAt,
            ),
      );
      if (_entries.length != before) changed = true;
    }

    // 2) Açık kayıtlar: yerelde varsa daha yeni taraf kazanır, yoksa eklenir
    final now = DateTime.now();
    final missing = <Map<String, dynamic>>[];
    for (final row in snapshot.open) {
      final qid = row['question_id']?.toString().trim() ?? '';
      if (qid.isEmpty) continue;
      final cloudState = MistakeLeitnerState(
        box: ((row['review_box'] as num?)?.toInt() ?? 1).clamp(
          LeitnerScheduler.minBox,
          LeitnerScheduler.maxBox,
        ),
        nextReviewAt: parse(row['next_review_at']) ?? now,
        streak: ((row['box4_streak'] as num?)?.toInt() ?? 0).clamp(0, 10),
      );
      final idx = _entries.indexWhere((e) => e.question.id == qid);
      if (idx == -1) {
        missing.add(row);
        continue;
      }
      final local = _entries[idx];
      final merge = MistakeSyncRules.resolveMistakeMerge(
        local: MistakeLeitnerState(
          box: local.reviewBox,
          nextReviewAt: local.nextReviewAt,
          streak: local.box4ConsecutiveCorrect,
        ),
        localChangedAt: local.updatedAt ?? local.lastReviewedAt,
        cloud: cloudState,
        cloudUpdatedAt: parse(row['updated_at']),
      );
      if (merge.source == 'cloud') {
        _entries[idx] = local.copyWith(
          reviewBox: cloudState.box,
          nextReviewAt: cloudState.nextReviewAt,
          box4ConsecutiveCorrect: cloudState.streak,
          updatedAt: parse(row['updated_at']),
        );
        changed = true;
      }
    }

    if (missing.isNotEmpty) {
      List<Question> fetched = const [];
      try {
        fetched = await questionRepository.fetchQuestionsByIds(
          missing.map((r) => r['question_id'].toString().trim()).toList(),
        );
      } catch (_) {}
      final byId = {for (final q in fetched) q.id: q};
      for (final row in missing) {
        final question = byId[row['question_id'].toString().trim()];
        if (question == null) continue;
        if (_entries.any((e) => e.question.id == question.id)) continue;
        final rawScope = (row['exam_scope'] as String?)?.trim();
        _entries.add(
          MistakeReviewEntry(
            question: question,
            examScope: (rawScope != null && rawScope.isNotEmpty)
                ? rawScope
                : 'lisans_gygk',
            reviewBox: ((row['review_box'] as num?)?.toInt() ?? 1).clamp(
              LeitnerScheduler.minBox,
              LeitnerScheduler.maxBox,
            ),
            nextReviewAt: parse(row['next_review_at']) ?? now,
            box4ConsecutiveCorrect: ((row['box4_streak'] as num?)?.toInt() ?? 0)
                .clamp(0, 10),
            updatedAt: parse(row['updated_at']),
          ),
        );
        changed = true;
      }
    }

    if (changed) unawaited(_storage.saveMistakeEntries(_entries));
  }

  /// Eski şema yolu: çözülmemiş yanlışları `question_attempt_logs`'tan çeker.
  ///
  /// Performans & Egress (`TASK-129`): Tüm soru havuzunu indirmek yerine
  /// yalnızca eksik `question_id` listesini [QuestionRepository.fetchQuestionsByIds]
  /// ile nokta atışı çeker; ID bulunamazsa yerel JSON üzerinden `text` eşleşmesine düşer.
  Future<void> _hydrateFromLegacyLogs(
    QuestionRepository questionRepository,
    CloudSyncRepository syncRepo,
  ) async {
    final unresolvedLogs = await syncRepo.fetchUnresolvedMistakes();
    if (unresolvedLogs.isEmpty) return;

    final pendingLogs = <Map<String, dynamic>>[];
    final missingIds = <String>[];
    final seenMissingIds = <String>{};

    for (final log in unresolvedLogs) {
      final qId = (log['question_id'] as String?)?.trim();
      final qText = (log['question_text'] as String?)?.trim();

      final alreadyExists = _entries.any(
        (m) =>
            (qId != null && qId.isNotEmpty && m.question.id == qId) ||
            (qText != null &&
                qText.isNotEmpty &&
                m.question.text.trim() == qText),
      );
      if (alreadyExists) continue;

      pendingLogs.add(log);
      if (qId != null && qId.isNotEmpty && seenMissingIds.add(qId)) {
        missingIds.add(qId);
      }
    }

    if (pendingLogs.isEmpty) return;

    final fetchedById = <String, Question>{};
    if (missingIds.isNotEmpty) {
      try {
        final matchedByIds = await questionRepository.fetchQuestionsByIds(
          missingIds,
        );
        for (final q in matchedByIds) {
          fetchedById[q.id] = q;
        }
      } catch (_) {}
    }

    final needsTextFallback = pendingLogs.any((log) {
      final qId = (log['question_id'] as String?)?.trim();
      final qText = (log['question_text'] as String?)?.trim();
      final resolvedById = qId != null && fetchedById.containsKey(qId);
      return !resolvedById && qText != null && qText.isNotEmpty;
    });

    List<Question> localPool = const <Question>[];
    if (needsTextFallback) {
      try {
        localPool = await questionRepository.loadAllQuestions();
      } catch (_) {
        localPool = defaultSampleQuestions;
      }
    }

    final localByText = <String, Question>{
      for (final q in localPool) q.text.trim(): q,
    };

    final now = DateTime.now();
    for (final log in pendingLogs) {
      final qId = (log['question_id'] as String?)?.trim();
      final qText = (log['question_text'] as String?)?.trim();

      final matched =
          (qId != null ? fetchedById[qId] : null) ??
          (qText != null ? localByText[qText] : null);
      if (matched == null) continue;

      final duplicate = _entries.any(
        (m) =>
            m.question.id == matched.id ||
            m.question.text.trim() == matched.text.trim(),
      );
      if (!duplicate) {
        final rawScope = (log['exam_scope'] as String?)?.trim();
        final reviewBox = ((log['review_box'] as num?)?.toInt() ?? 1).clamp(
          LeitnerScheduler.minBox,
          LeitnerScheduler.maxBox,
        );
        final nextReview = log['next_review_at'] is String
            ? (DateTime.tryParse(log['next_review_at'] as String) ?? now)
            : now;
        final streak = ((log['box4_streak'] as num?)?.toInt() ?? 0).clamp(
          0,
          10,
        );
        _entries.add(
          MistakeReviewEntry(
            question: matched,
            examScope: (rawScope != null && rawScope.isNotEmpty)
                ? rawScope
                : (matched.examScopes.isNotEmpty
                      ? matched.examScopes.first
                      : 'lisans_gk'),
            reviewBox: reviewBox,
            nextReviewAt: nextReview,
            box4ConsecutiveCorrect: streak,
          ),
        );
      }
    }

    unawaited(_storage.saveMistakeEntries(_entries));
  }

  /// Oturum kapatıldığında veya kullanıcı değiştiğinde yerel yanlış defterini temizler.
  void clearLocal() {
    _entries.clear();
    unawaited(_storage.saveMistakeEntries([]));
  }

  /// Birim ve widget testlerinde state izolasyonu sağlamak için listeyi temizler.
  void clearForTest() {
    _entries.clear();
  }
}
