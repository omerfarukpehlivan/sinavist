import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sinavist/features/exams/data/models/exam_selection.dart';
import 'package:sinavist/features/lessons/data/curriculum_registry.dart';
import 'package:sinavist/features/lessons/presentation/lesson_topics_screen.dart';
import 'package:sinavist/features/lessons/presentation/lessons_screen.dart';
import 'package:sinavist/features/lessons/presentation/topic_tests_screen.dart';
import 'package:sinavist/features/quiz/data/models/question.dart';
import 'package:sinavist/features/quiz/data/question_repository.dart';
import 'package:sinavist/features/quiz/presentation/quiz_screen.dart';

/// `TASK-201`: E-KPSS görme seçiminde ana akış ekran okuyucu ve büyük punto
/// ile kullanılabilir.
void main() {
  const selection = ExamSelection.ekpss(
    disabilityGroup: DisabilityGroup.azGoren,
  );
  const topic = 'Atatürk İlke ve İnkılapları';
  final poolJson = jsonEncode([
    for (var i = 0; i < 12; i++)
      {
        'id': 'q$i',
        'lesson': 'Tarih',
        'topic': topic,
        'text':
            r'$\dfrac{3}{4}$ oranının anlamı aşağıdakilerden hangisidir? ' * 2,
        'options': [
          r'$4\sqrt{7}$',
          'Cumhuriyetçilik ve millî egemenlik',
          'C',
          'D',
          'E',
        ],
        'correctIndex': 0,
        'explanation': 'Açıklama',
        'exam_scopes': ['ekpss_common'],
      },
  ]);
  QuestionRepository repo() =>
      QuestionRepository(assetLoader: (_) async => poolJson);

  setUp(() {
    QuestionRepository.clearCacheForTest();
    CurriculumRegistry.registerPoolTestCounts(selection, const {
      'Tarih': {topic: 2},
    });
  });
  tearDown(CurriculumRegistry.clearPoolTestCounts);

  Future<void> pump(WidgetTester tester, Widget screen, double scale) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          activeExamSelectionProvider.overrideWithValue(selection),
          questionRepositoryProvider.overrideWithValue(repo()),
          poolTestCountsProvider.overrideWith((ref) async => null),
        ],
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: screen,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  final tarih = () =>
      CurriculumRegistry.resolve(selection).allLessons
          .firstWhere((l) => l.name == 'Tarih')
          .toLesson();

  final screens = <String, Widget Function()>{
    'Dersler': () => const LessonsScreen(),
    'Konular': () => LessonTopicsScreen(lesson: tarih()),
    'Konu testleri': () => TopicTestsScreen(
      lessonName: 'Tarih',
      topic: topic,
      selection: selection,
      questionRepository: repo(),
    ),
    'Soru': () => QuizScreen(
      questions: QuestionRepository.parseQuestionsJsonSync(poolJson),
      examSelection: selection,
    ),
  };

  for (final entry in screens.entries) {
    testWidgets('${entry.key}: %200 yazı boyutunda taşma yok', (tester) async {
      await pump(tester, entry.value(), 2);
      expect(tester.takeException(), isNull);
    });

    testWidgets('${entry.key}: dokunulabilir her öğenin etiketi var', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pump(tester, entry.value(), 1);
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      handle.dispose();
    });
  }

  testWidgets('Soru ve şıklar ham LaTeX yerine sözle okunur', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(tester, screens['Soru']!(), 1);

    expect(
      find.bySemanticsLabel(RegExp(r'3 bölü 4 oranının anlamı')),
      findsWidgets,
    );
    expect(
      find.bySemanticsLabel(RegExp(r'A şıkkı \(.*\): 4 karekök 7')),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel(RegExp(r'\\(dfrac|sqrt)')), findsNothing);
    handle.dispose();
  });

  test('Görme kitapçığında şekilli soru gelmez', () {
    const question = Question(
      id: 'sekil',
      lesson: 'Matematik & Geometri',
      topic: 'Konu',
      text: 'Soru',
      options: ['A', 'B'],
      correctIndex: 0,
      explanation: '',
      examScopes: ['ekpss_common'],
      figureSvg: '<svg></svg>',
    );
    for (final group in DisabilityGroup.values) {
      expect(
        question.matchesSelection(ExamSelection.ekpss(disabilityGroup: group)),
        group.bookletKey != 'gorme',
        reason: group.key,
      );
    }
  });
}
