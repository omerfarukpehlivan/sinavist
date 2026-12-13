import 'package:flutter_test/flutter_test.dart';
import 'package:sinavist/features/stats/data/models/quiz_session_record.dart';
import 'package:sinavist/features/stats/data/study_stats_notifier.dart';

/// `TASK-203`: bir sınav kapsamında çözülen test başka kapsamda "çözüldü" görünmez.
void main() {
  QuizSessionRecord session(String scope, int test) => QuizSessionRecord(
    id: '$scope-$test',
    title: 'Tarih · Atatürk İlke ve İnkılapları · Test $test',
    lesson: 'Tarih',
    examScope: scope,
    totalQuestions: 10,
    correctCount: 6,
    wrongCount: 4,
    emptyCount: 0,
    netScore: 5,
    earnedXp: 60,
    durationSeconds: 300,
    completedAt: DateTime(2026, 12, 1),
  );

  test('TASK-203: konu testi ilerlemesi sınav kapsamına göre ayrılır', () {
    final stats = StudyStatsState(
      sessionHistory: [session('lisans_gk', 1), session('ekpss_lisans', 2)],
    );
    Set<int> solved(String? scope) => stats.solvedTestNumbersForTopic(
      lesson: 'Tarih',
      topic: 'Atatürk İlke ve İnkılapları',
      examScope: scope,
    );

    expect(solved('lisans_gygk'), {1});
    expect(solved('ekpss_lisans'), {2});
    expect(solved('ekpss_onlisans'), isEmpty);
    expect(solved(null), {1, 2});
    expect(
      stats.statsSummaryForScope('ekpss_lisans').solvedByLesson['Tarih'],
      10,
    );
  });
}
