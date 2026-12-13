import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sinavist/features/exams/data/models/exam_selection.dart';
import 'package:sinavist/features/lessons/data/curriculum_registry.dart';
import 'package:sinavist/features/lessons/presentation/lesson_topics_screen.dart';
import 'package:sinavist/features/quiz/data/question_repository.dart';

/// `TASK-197`: Dört engel grubu ve üç düzeyde boş açılan konu testi yoktur.
void main() {
  final fixture = jsonDecode(
    File('docs/parity_fixtures/pool_test_counts.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  final poolJson = jsonEncode([
    for (final row in (fixture['pool'] as List).cast<Map<String, dynamic>>())
      for (var i = 0; i < (row['questions'] as int); i++)
        {
          'id': '${row['topic']}_$i',
          'lesson': row['lesson'],
          'topic': row['topic'],
          'text': 'Soru $i',
          'options': ['A', 'B', 'C', 'D', 'E'],
          'correctIndex': 0,
          'explanation': 'Açıklama',
          'exam_scopes': row['examScopes'],
          'source_variant': ?row['sourceVariant'],
        },
  ]);
  QuestionRepository repo() =>
      QuestionRepository(assetLoader: (_) async => poolJson);

  setUp(QuestionRepository.clearCacheForTest);
  tearDown(CurriculumRegistry.clearPoolTestCounts);

  for (final level in EducationLevel.values) {
    for (final group in DisabilityGroup.values) {
      test(
        'E-KPSS ${level.key} ${group.key}: test sayısı olan her konu dolu',
        () async {
          final selection = ExamSelection.ekpss(
            educationLevel: level,
            disabilityGroup: group,
          );
          final repository = repo();
          CurriculumRegistry.registerPoolTestCounts(
            selection,
            (await repository.fetchPoolTestCounts(selection))!,
          );

          var openTopics = 0;
          for (final lesson in CurriculumRegistry.resolve(
            selection,
          ).allLessons) {
            for (final topic in lesson.topics) {
              final questions = await repository.fetchQuestions(
                lesson: lesson.name,
                topic: topic,
                strictTopicFilter: true,
                selection: selection,
                limit: 500,
              );
              expect(
                lesson.testCountForTopic(topic),
                (questions.length / 10).ceil(),
                reason: '${lesson.name} / $topic',
              );
              if (questions.isNotEmpty) openTopics++;
            }
          }
          expect(openTopics, greaterThan(0));
        },
      );
    }
  }

  testWidgets('Sorusu olmayan E-KPSS konusu "Yakında" görünür ve açılmaz', (
    tester,
  ) async {
    const selection = ExamSelection.ekpss();
    CurriculumRegistry.registerPoolTestCounts(selection, const {
      'Tarih': {'Atatürk İlke ve İnkılapları': 3},
    });
    final tarih = CurriculumRegistry.resolve(selection).allLessons
        .firstWhere((l) => l.name == 'Tarih')
        .toLesson();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          activeExamSelectionProvider.overrideWithValue(selection),
          questionRepositoryProvider.overrideWithValue(repo()),
          poolTestCountsProvider.overrideWith((ref) async => null),
        ],
        child: MaterialApp(home: LessonTopicsScreen(lesson: tarih)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('0/3 Test'), findsOneWidget);
    expect(find.text('Yakında'), findsNWidgets(tarih.topics.length - 1));
  });
}
