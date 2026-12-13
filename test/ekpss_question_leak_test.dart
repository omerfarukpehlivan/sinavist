import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sinavist/features/exams/data/branch_mock_exam_generator.dart';
import 'package:sinavist/features/exams/data/models/exam_selection.dart';
import 'package:sinavist/features/lessons/data/curriculum_registry.dart';
import 'package:sinavist/features/quiz/data/models/question.dart';
import 'package:sinavist/features/quiz/data/question_repository.dart';
import 'package:sinavist/features/quiz/presentation/quiz_screen.dart';

/// `TASK-196`: E-KPSS'ye özel soru aktif olsa bile KPSS B kullanıcısının soru
/// seçen hiçbir yolunda dönmez.
///
/// Angular/Web karşılığı: Sahte HTTP yanıtıyla servis katmanını test etmek.
void main() {
  Map<String, dynamic> row(String id, List<String> scopes, {String? variant}) =>
      {
        'id': id,
        'lesson': 'Tarih',
        'topic': 'Atatürk İlke ve İnkılapları',
        'text': 'Soru $id',
        'options': ['A', 'B', 'C', 'D', 'E'],
        'correctIndex': 0,
        'explanation': 'Açıklama',
        'distractorTrap': 'Tuzak',
        'exam_scopes': scopes,
        'source_variant': ?variant,
      };

  final mixedPool = jsonEncode([
    row('ekpss_standard', ['ekpss_common'], variant: 'standard'),
    row('ekpss_simple', ['ekpss_common'], variant: 'simplified'),
    row('ekpss_untagged', ['ekpss_lisans']),
    row('shared_standard', [
      'lisans_gk',
      'b_grubu_gk',
      'ekpss_common',
    ], variant: 'standard'),
    row('shared_untagged', ['lisans_gk', 'b_grubu_gk', 'ekpss_common']),
  ]);
  const bIds = {'shared_standard', 'shared_untagged'};

  QuestionRepository repoWith(String pool) =>
      QuestionRepository(assetLoader: (_) async => pool);

  Set<String> idsOf(Iterable<Question> questions) =>
      questions.map((q) => q.id).toSet();

  setUp(QuestionRepository.clearCacheForTest);

  for (final level in EducationLevel.values) {
    final selection = ExamSelection.bGrubu(educationLevel: level);

    test(
      'KPSS B ${level.key}: hiçbir soru yolu E-KPSS sorusu döndürmez',
      () async {
        final repo = repoWith(mixedPool);

        expect(idsOf(await repo.fetchQuestions(selection: selection)), bIds);
        expect(
          idsOf(
            await repo.fetchQuestions(
              lesson: 'Tarih',
              topic: 'Atatürk İlke ve İnkılapları',
              selection: selection,
            ),
          ),
          bIds,
        );
        expect(
          idsOf(await repo.fetchDistractorHuntQuestions(selection: selection)),
          bIds,
        );
        expect(
          idsOf(await repo.getQuestionsByLesson('Tarih', selection: selection)),
          bIds,
        );
        expect(await repo.fetchTopicTestCounts('Tarih', selection: selection), {
          'Atatürk İlke ve İnkılapları': 1,
        });
        final tarih = CurriculumRegistry.resolve(selection).activeLessons
            .firstWhere((lesson) => lesson.name == 'Tarih');
        final exam = await repo.generateMockExamFromBlueprint(
          BranchMockExamGenerator.buildBlueprint(
            lesson: tarih,
            selection: selection,
          ),
          selection: selection,
        );
        expect(exam.questions, isNotEmpty);
        expect(idsOf(exam.questions).difference(bIds), isEmpty);
      },
    );
  }

  test('Seçim verilmeyen yollar KPSS Lisans süzgeciyle çalışır', () async {
    final repo = repoWith(mixedPool);

    expect(idsOf(await repo.fetchQuestions()), bIds);
    expect(idsOf(await repo.fetchAllFromPool()), bIds);
    expect(idsOf(await repo.fetchDistractorHuntQuestions()), bIds);
    expect(idsOf(await repo.getQuestionsByLesson('Tarih')), bIds);
  });

  test('Süzgeç boş dönerse süzülmemiş havuza düşülmez', () async {
    final repo = repoWith(
      jsonEncode([
        row('ekpss_only', ['ekpss_common']),
      ]),
    );

    expect(await repo.fetchQuestions(lesson: 'Tarih'), isEmpty);
    expect(await repo.fetchQuestions(), isEmpty);
    expect(await repo.fetchDistractorHuntQuestions(), isEmpty);
  });

  for (final group in [DisabilityGroup.isitme1, DisabilityGroup.zihinsel]) {
    test(
      'E-KPSS ${group.key}: sade ve etiketsiz sorular, standard yok',
      () async {
        final questions = await repoWith(mixedPool).fetchQuestions(
          selection: ExamSelection.ekpss(disabilityGroup: group),
        );

        expect(idsOf(questions), {
          'ekpss_simple',
          'ekpss_untagged',
          'shared_untagged',
        });
      },
    );
  }

  test('İndirilen E-KPSS paketi başka engel grubunda yeniden süzülür', () {
    final downloaded = QuestionRepository.parseQuestionsJsonSync(mixedPool);

    expect(
      idsOf(
        Question.visibleInDownload(
          downloaded,
          const ExamSelection.ekpss(disabilityGroup: DisabilityGroup.zihinsel),
        ),
      ),
      {'ekpss_simple', 'ekpss_untagged', 'shared_untagged'},
    );
    expect(
      Question.visibleInDownload(downloaded, ExamSelection.initial),
      hasLength(downloaded.length),
    );
  });

  testWidgets(
    'B dışı seçimde boş havuz başka sınavın örnek sorusunu göstermez',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: QuizScreen(
              lessonFilter: 'Tarih',
              examSelection: const ExamSelection.ekpss(),
              questionRepository: repoWith(
                jsonEncode([
                  row('b_only', ['lisans_gk']),
                ]),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Soru Havuzu Hazırlanıyor'), findsOneWidget);
    },
  );
}
