import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sinavist/features/quiz/data/models/quiz_result.dart';
import 'package:sinavist/features/quiz/data/question_repository.dart';
import 'package:sinavist/features/quiz/presentation/quiz_result_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('TASK-87/189: Sabit Deneme Okuyucusu & Net Karnesi', () {
    Map<String, dynamic> row(
      int position,
      String lesson, {
      bool valid = true,
    }) => {
      'position': position,
      'section_id': lesson,
      'question': valid
          ? {
              'id': 'q_$position',
              'lesson': lesson,
              'topic': 'Konu',
              'prompt_text': '$lesson soru $position',
              'interaction_data': {
                'options': ['A', 'B', 'C', 'D', 'E'],
                'correctIndex': position % 5,
              },
              'explanation': 'Açıklama',
              'distractor_trap': 'B şıkkı tuzaktır.',
              'difficulty': 2,
            }
          : null,
    };

    test('TASK-190: Sabit deneme satırları position sırasıyla okunur, orderIndex 1..N yeniden yazılır', () {
      final parsed = QuestionRepository.parseFixedMockExamRows([
        row(3, 'Tarih'),
        row(1, 'Türkçe'),
        row(2, 'Matematik & Geometri'),
      ]);
      expect(parsed.map((q) => q.id), equals(['q_1', 'q_2', 'q_3']));
      expect(parsed.map((q) => q.orderIndex), equals([1, 2, 3]));
      expect(parsed.first.options.length, equals(5));
      expect(parsed.last.correctIndex, equals(3));
    });

    test('TASK-190: Sorusu okunamayan (RLS ile gizli) satırlar atlanır, deneme çökmez', () {
      final parsed = QuestionRepository.parseFixedMockExamRows([
        row(1, 'Türkçe'),
        row(2, 'Türkçe', valid: false),
        'bozuk satır',
        row(3, 'Tarih'),
      ]);
      expect(parsed.map((q) => q.id), equals(['q_1', 'q_3']));
      expect(parsed.map((q) => q.orderIndex), equals([1, 2]));
    });

    test('QuizResult ve LessonResult 4 yanlış 1 doğru net hesabını ders bazında doğru yapmalı', () {
      final lessonBreakdown = {
        'Tarih': const LessonResult(
          lesson: 'Tarih',
          totalQuestions: 27,
          correctCount: 20,
          wrongCount: 4,
          emptyCount: 3,
        ),
        'Coğrafya': const LessonResult(
          lesson: 'Coğrafya',
          totalQuestions: 18,
          correctCount: 15,
          wrongCount: 2,
          emptyCount: 1,
        ),
        'Vatandaşlık': const LessonResult(
          lesson: 'Vatandaşlık',
          totalQuestions: 9,
          correctCount: 7,
          wrongCount: 1,
          emptyCount: 1,
        ),
        'Güncel Bilgiler': const LessonResult(
          lesson: 'Güncel Bilgiler',
          totalQuestions: 6,
          correctCount: 5,
          wrongCount: 1,
          emptyCount: 0,
        ),
      };

      // Tarih: 20 - (4 / 4) = 19.00 Net
      expect(lessonBreakdown['Tarih']!.net, equals(19.0));
      // Coğrafya: 15 - (2 / 4) = 14.50 Net
      expect(lessonBreakdown['Coğrafya']!.net, equals(14.5));
      // Vatandaşlık: 7 - (1 / 4) = 6.75 Net
      expect(lessonBreakdown['Vatandaşlık']!.net, equals(6.75));
      // Güncel Bilgiler: 5 - (1 / 4) = 4.75 Net
      expect(lessonBreakdown['Güncel Bilgiler']!.net, equals(4.75));

      final result = QuizResult(
        totalQuestions: 60,
        correctCount: 47,
        wrongCount: 8,
        emptyCount: 5,
        lessonBreakdown: lessonBreakdown,
      );

      // Toplam: 47 - (8 / 4) = 45.00 Net
      expect(result.net, equals(45.0));
      expect(result.hasLessonBreakdown, isTrue);
    });

    testWidgets('QuizResultScreen ders bazlı net karnesini başarıyla çizmeli', (
      tester,
    ) async {
      final lessonBreakdown = {
        'Tarih': const LessonResult(
          lesson: 'Tarih',
          totalQuestions: 27,
          correctCount: 20,
          wrongCount: 4,
          emptyCount: 3,
        ),
        'Coğrafya': const LessonResult(
          lesson: 'Coğrafya',
          totalQuestions: 18,
          correctCount: 15,
          wrongCount: 2,
          emptyCount: 1,
        ),
        'Vatandaşlık': const LessonResult(
          lesson: 'Vatandaşlık',
          totalQuestions: 9,
          correctCount: 7,
          wrongCount: 1,
          emptyCount: 1,
        ),
        'Güncel Bilgiler': const LessonResult(
          lesson: 'Güncel Bilgiler',
          totalQuestions: 6,
          correctCount: 5,
          wrongCount: 1,
          emptyCount: 0,
        ),
      };

      final result = QuizResult(
        totalQuestions: 60,
        correctCount: 47,
        wrongCount: 8,
        emptyCount: 5,
        lessonBreakdown: lessonBreakdown,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: QuizResultScreen(
            result: result,
            testTitle: 'Genel Kültür Denemesi #1',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Ders Bazlı Net Karnesi'), findsOneWidget);
      expect(find.text('Tarih (27 Soru)'), findsOneWidget);
      expect(find.text('19.00 Net'), findsOneWidget);
      expect(find.text('Coğrafya (18 Soru)'), findsOneWidget);
      expect(find.text('14.50 Net'), findsOneWidget);
      expect(find.text('Vatandaşlık (9 Soru)'), findsOneWidget);
      expect(find.text('6.75 Net'), findsOneWidget);
      expect(find.text('Güncel Bilgiler (6 Soru)'), findsOneWidget);
      expect(find.text('4.75 Net'), findsOneWidget);
    });
  });
}
