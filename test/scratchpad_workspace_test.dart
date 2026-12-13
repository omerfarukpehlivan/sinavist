import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sinavist/app/theme.dart';
import 'package:sinavist/features/quiz/data/models/question.dart';
import 'package:sinavist/features/quiz/data/models/quiz_mode.dart';
import 'package:sinavist/features/quiz/presentation/quiz_screen.dart';
import 'package:sinavist/features/quiz/presentation/widgets/option_tile.dart';
import 'package:sinavist/features/quiz/presentation/widgets/scratchpad/scratchpad_answer_strip.dart';
import 'package:sinavist/features/quiz/presentation/widgets/scratchpad/scratchpad_workspace.dart';
import 'package:shared_preferences/shared_preferences.dart';

const Question _matQ1 = Question(
  id: 'mat_t1',
  lesson: 'Matematik & Geometri',
  topic: 'Denklemler',
  text: '2x + 3 = 11 ise x kaçtır?',
  options: ['2', '4', '5', '6', '8'],
  correctIndex: 1,
  explanation: '2x = 8 olduğundan x = 4 bulunur.',
  difficulty: '1',
);

const Question _tarQ1 = Question(
  id: 'tar_t1',
  lesson: 'Tarih',
  topic: 'İslamiyet Öncesi Türk Tarihi',
  text: 'İlk Türk devleti aşağıdakilerden hangisidir?',
  options: ['Asya Hun', 'Göktürk', 'Uygur', 'Karahanlı', 'Gazneli'],
  correctIndex: 0,
  explanation: 'Tarihte bilinen ilk Türk devleti Asya Hun Devleti\'dir.',
  difficulty: '1',
);

const Question _matQ2 = Question(
  id: 'mat_t2',
  lesson: 'Matematik & Geometri',
  topic: 'Oran Orantı',
  text: '3x = 15 ise x + 2 kaçtır?',
  options: ['5', '6', '7', '8', '9'],
  correctIndex: 2,
  explanation: 'x = 5 olduğundan x + 2 = 7 olur.',
  difficulty: '1',
);

Future<void> _pumpQuiz(
  WidgetTester tester, {
  required Size size,
  required List<Question> questions,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        theme: AppTheme.light,
        home: QuizScreen(
          key: UniqueKey(),
          questions: questions,
          mode: QuizMode.exam,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('TASK-194: Karalama Kâğıdı (ScratchpadWorkspace) Widget Testleri', () {
    testWidgets('1. Tarih sorusunda Karala düğmesi yok, matematikte var', (
      tester,
    ) async {
      await _pumpQuiz(
        tester,
        size: const Size(1194, 834),
        questions: const [_tarQ1],
      );
      expect(find.byKey(ScratchpadKeys.entryButton), findsNothing);

      await _pumpQuiz(
        tester,
        size: const Size(1194, 834),
        questions: const [_matQ1, _tarQ1, _matQ2],
      );
      expect(find.byKey(ScratchpadKeys.entryButton), findsOneWidget);
    });

    testWidgets(
      '2. 1194x834 sideBySide, 820x1180 stacked, 390x844 phone düzenleri seçilir',
      (tester) async {
        // sideBySide
        await _pumpQuiz(
          tester,
          size: const Size(1194, 834),
          questions: const [_matQ1, _tarQ1, _matQ2],
        );
        await tester.tap(find.byKey(ScratchpadKeys.entryButton));
        await tester.pumpAndSettle();
        expect(find.byKey(ScratchpadKeys.sideBySide), findsOneWidget);

        // stacked
        await _pumpQuiz(
          tester,
          size: const Size(820, 1180),
          questions: const [_matQ1, _tarQ1, _matQ2],
        );
        await tester.tap(find.byKey(ScratchpadKeys.entryButton));
        await tester.pumpAndSettle();
        expect(find.byKey(ScratchpadKeys.stacked), findsOneWidget);

        // phone
        await _pumpQuiz(
          tester,
          size: const Size(390, 844),
          questions: const [_matQ1, _tarQ1, _matQ2],
        );
        await tester.tap(find.byKey(ScratchpadKeys.entryButton));
        await tester.pumpAndSettle();
        expect(find.byKey(ScratchpadKeys.phone), findsOneWidget);
      },
    );

    testWidgets(
      '3-7. Kalem çizimi, stylusOnly avuç içi reddi, geri al/yinele, soru geçişi ve kapatma belleği korur',
      (tester) async {
        await _pumpQuiz(
          tester,
          size: const Size(1194, 834),
          questions: const [_matQ1, _tarQ1, _matQ2],
        );
        await tester.tap(find.byKey(ScratchpadKeys.entryButton));
        await tester.pumpAndSettle();

        // 3. Kalem (stylus) ile çiz → 1 çizgi + "Kalem algılandı" SnackBar
        final canvasCenter = tester.getCenter(
          find.byKey(ScratchpadKeys.canvas),
        );
        final stylus = await tester.startGesture(
          canvasCenter,
          kind: PointerDeviceKind.stylus,
        );
        await stylus.moveBy(const Offset(30, 0));
        await stylus.moveBy(const Offset(30, 0));
        await stylus.moveBy(const Offset(30, 0));
        await stylus.up();
        await tester.pumpAndSettle();

        ScratchpadWorkspace ws() => tester.widget<ScratchpadWorkspace>(
          find.byType(ScratchpadWorkspace),
        );

        expect(ws().controller.page.strokes.length, equals(1));
        expect(find.textContaining('Kalem algılandı'), findsOneWidget);

        // SnackBar'ı kapat ki alt cevap şeridi örtülmesin
        ScaffoldMessenger.of(tester.element(find.byType(ScratchpadWorkspace)))
            .hideCurrentSnackBar();
        await tester.pumpAndSettle();

        // 4. Ardından parmak (touch) ile çiz → yalnızca kalem aktif, çizgi sayısı hâlâ 1
        final touch = await tester.startGesture(
          canvasCenter + const Offset(0, 40),
          kind: PointerDeviceKind.touch,
        );
        await touch.moveBy(const Offset(30, 0));
        await touch.up();
        await tester.pumpAndSettle();
        expect(ws().controller.page.strokes.length, equals(1));

        // 5. Geri al → 0; Yinele → 1
        await tester.tap(find.byTooltip('Geri al'));
        await tester.pumpAndSettle();
        expect(ws().controller.page.strokes.length, equals(0));

        await tester.tap(find.byTooltip('Yinele'));
        await tester.pumpAndSettle();
        expect(ws().controller.page.strokes.length, equals(1));

        // 6. Şeritteki B şıkkına (pill 1) dokun → B seçili
        await tester.tap(find.byKey(ScratchpadKeys.pill(1)));
        await tester.pumpAndSettle();
        final strip = tester.widget<ScratchpadAnswerStrip>(
          find.byType(ScratchpadAnswerStrip),
        );
        expect(strip.statuses[1], equals(OptionStatus.selected));

        // Sonraki → tar_t1: ScratchpadWorkspace yok (uygun değil)
        await tester.tap(find.text('Sonraki Soru'));
        await tester.pumpAndSettle();
        expect(find.byType(ScratchpadWorkspace), findsNothing);

        // Bir sonraki → mat_t2: workspace tekrar var ve çizgiler boş
        await tester.tap(find.text('Sonraki Soru'));
        await tester.pumpAndSettle();
        expect(find.byType(ScratchpadWorkspace), findsOneWidget);
        expect(ws().controller.page.strokes, isEmpty);

        // Önceki x2 → mat_t1: çizgi sayısı hâlâ 1
        await tester.tap(find.byTooltip('Önceki Soru'));
        await tester.pumpAndSettle();
        expect(find.byType(ScratchpadWorkspace), findsNothing);

        await tester.tap(find.text('Önceki Soru'));
        await tester.pumpAndSettle();
        expect(find.byType(ScratchpadWorkspace), findsOneWidget);
        expect(ws().controller.page.strokes.length, equals(1));

        // 7. Kapat → workspace yok, normal gövde var; Karala'ya tekrar bas → çizgi hâlâ 1
        await tester.tap(find.byTooltip('Karalama kâğıdını kapat'));
        await tester.pumpAndSettle();
        expect(find.byType(ScratchpadWorkspace), findsNothing);
        expect(find.byKey(ScratchpadKeys.entryButton), findsOneWidget);

        await tester.tap(find.byKey(ScratchpadKeys.entryButton));
        await tester.pumpAndSettle();
        expect(ws().controller.page.strokes.length, equals(1));
      },
    );

    testWidgets(
      '8. phone düzeninde questionToggle katmanı açar, karartmaya dokunmak kapatır',
      (tester) async {
        await _pumpQuiz(
          tester,
          size: const Size(390, 844),
          questions: const [_matQ1, _tarQ1, _matQ2],
        );
        await tester.tap(find.byKey(ScratchpadKeys.entryButton));
        await tester.pumpAndSettle();
        expect(find.byKey(ScratchpadKeys.phone), findsOneWidget);

        // Başlangıçta kapalı: Soruyu göster ipucu görünür
        expect(find.byTooltip('Soruyu göster'), findsOneWidget);

        // Aç
        await tester.tap(find.byKey(ScratchpadKeys.questionToggle));
        await tester.pumpAndSettle();
        expect(find.byTooltip('Soruyu gizle'), findsOneWidget);
        expect(find.text(_matQ1.text), findsOneWidget);

        // Karartmaya (ekranın alt kısmına, answerStrip'in hemen üstüne) dokun → kapanır
        await tester.tapAt(const Offset(195, 760));
        await tester.pumpAndSettle();
        expect(find.byTooltip('Soruyu göster'), findsOneWidget);
      },
    );
  });
}
