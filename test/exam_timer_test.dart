import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sinavist/features/exams/presentation/exams_screen.dart';
import 'package:sinavist/features/quiz/data/models/question.dart';
import 'package:sinavist/features/quiz/presentation/quiz_screen.dart';

void main() {
  group('Süreli Sınav ve Sayaç (ExamTimer) Testleri', () {
    const testQuestions = [
      Question(
        id: 'timer_q1',
        lesson: 'Genel Kültür',
        topic: 'Deneme Sorusu',
        text: 'Deneme sınavı soru metni.',
        options: ['A', 'B', 'C', 'D', 'E'],
        correctIndex: 0,
        explanation: 'Açıklama',
      ),
    ];

    testWidgets(
      'Süreli deneme başlatıldığında sayaç rozeti görünmeli ve süre bitince otomatik sonuç ekranına geçmeli',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        // 3 saniyelik süreli deneme başlat
        await tester.pumpWidget(
          const ProviderScope(
            child: MaterialApp(
              home: QuizScreen(
                questions: testQuestions,
                examDuration: Duration(seconds: 3),
                customTitle: 'Genel Kültür Denemesi',
              ),
            ),
          ),
        );

        // Başlığın ve 00:03 süresinin ekranda olduğunu doğrula
        expect(find.text('Genel Kültür Denemesi'), findsOneWidget);
        expect(find.text('00:03'), findsOneWidget);

        // 1 saniye ilerlet -> 00:02 olmalı
        await tester.pump(const Duration(seconds: 1));
        expect(find.text('00:02'), findsOneWidget);

        // 1 saniye daha ilerlet -> 00:01 olmalı
        await tester.pump(const Duration(seconds: 1));
        expect(find.text('00:01'), findsOneWidget);

        // Son saniyeyi de ilerlet -> Süre bittiğinde otomatik _finishQuiz çağrılmalı
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();

        // Sonuç karnesinin açıldığını doğrula
        expect(find.text('Test Tamamlandı!'), findsOneWidget);
        expect(find.text('Test Sonucu'), findsOneWidget);
        expect(find.text('Ana Sayfaya Dön'), findsOneWidget);
      },
    );

    testWidgets(
      'ExamsScreen sınav düzeni ve hazır deneme paketlerini eksiksiz render eder',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          const ProviderScope(
            child: MaterialApp(home: Scaffold(body: ExamsScreen())),
          ),
        );
        await tester.pumpAndSettle();

        // Temel sınav düzeni metinleri (B Grubu Tam GY-GK 120 Soru / 130 dk)
        expect(find.text('Deneme sınavları'), findsOneWidget);
        expect(find.text('Sınav düzeni'), findsOneWidget);
        expect(find.text('Soru sayısı'), findsOneWidget);
        expect(find.text('120'), findsOneWidget);
        expect(find.text('Süre'), findsOneWidget);
        expect(find.text('130 dakika'), findsOneWidget);
        expect(find.text('Net hesabı'), findsOneWidget);
        expect(find.text('4 yanlış 1 doğruyu götürür'), findsOneWidget);
        expect(find.text('Denemeyi Başlat'), findsWidgets);

        // TASK-190: Eski dinamik paketler yerine yayımlanan sabit deneme listelenir
        expect(find.text('Yayımlanan Denemeler'), findsOneWidget);
        expect(find.text('Sınavist KPSS GY-GK Denemesi 1'), findsOneWidget);
        expect(find.text('Hazır Deneme Paketleri'), findsNothing);
        expect(find.text('Tarih & Coğrafya Kamp Denemesi'), findsNothing);
        expect(find.text('15 Dakika Hızlı Mola Denemesi'), findsNothing);

        // Test ortamında Supabase yoktur: sabit deneme yüklenemeyince çökmeden
        // kullanıcıya bilgi verilir (havuzdan rastgele soru seçilmez).
        await tester.tap(find.text('Sınavist KPSS GY-GK Denemesi 1'));
        await tester.pumpAndSettle();

        expect(find.byType(QuizScreen), findsNothing);
        expect(find.text('Soru Havuzu Hazırlanıyor'), findsOneWidget);
      },
    );
  });
}
