import 'package:sinavist/features/exams/data/models/exam_selection.dart';
import 'package:sinavist/features/quiz/data/models/question.dart';

/// Ders → konu → 10'luk test sayısı (`TASK-197`).
///
/// Angular/Web Karşılığı: Sunucudan gelen sayımları tutan
/// `Record<string, Record<string, number>>` DTO'su (`pool-counts.ts`).
typedef PoolTestCounts = Map<String, Map<String, int>>;

/// Havuzdan [selection] için görünen soruları sayar; konu başına
/// `ceil(soru / 10)` test döner. Görünen sorusu olmayan konu haritada yer almaz.
/// Ortak beklenen çıktılar: `docs/parity_fixtures/pool_test_counts.json`.
PoolTestCounts buildPoolTestCounts(
  Iterable<Question> questions,
  ExamSelection selection,
) {
  final counts = <String, Map<String, int>>{};
  for (final q in questions) {
    if (q.topic.isEmpty || !q.matchesSelection(selection)) continue;
    final lesson = counts.putIfAbsent(q.lesson, () => <String, int>{});
    lesson[q.topic] = (lesson[q.topic] ?? 0) + 1;
  }
  return {
    for (final entry in counts.entries)
      entry.key: entry.value.map(
        (topic, count) => MapEntry(topic, (count / 10).ceil()),
      ),
  };
}
