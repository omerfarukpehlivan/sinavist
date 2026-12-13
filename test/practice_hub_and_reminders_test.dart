import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sinavist/app/theme.dart';
import 'package:sinavist/features/home/presentation/home_screen.dart';
import 'package:sinavist/features/mistakes/presentation/mistakes_screen.dart';
import 'package:sinavist/features/planner/presentation/study_planner_screen.dart';
import 'package:sinavist/features/practice/presentation/practice_hub_screen.dart';
import 'package:sinavist/features/quiz/data/question_repository.dart';
import 'package:sinavist/features/quiz/presentation/quiz_screen.dart';
import 'package:sinavist/shared/widgets/tugrul_avatar.dart';

void main() {
  group('PracticeHubScreen Widget Testleri', () {
    testWidgets(
      'PracticeHubScreen maskot, 4 temel çalışma modu, çeldirici avı ve mini oyunları eksiksiz gösterir',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1600);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.light,
              home: const Scaffold(body: PracticeHubScreen()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Tuğrul antrenman karakteri ve sayfa başlığı
        expect(find.text('Antrenman Sahası'), findsOneWidget);
        expect(find.byType(TugrulAvatar), findsWidgets);

        // 2. Birincil & tekrar çalışma modları
        expect(find.text('Çalışma türleri'), findsOneWidget);
        expect(find.text('Konu testi'), findsOneWidget);
        expect(find.text('Bilgi kartları'), findsOneWidget);
        expect(find.text('Yanlış defteri'), findsOneWidget);
        expect(find.text('Deneme sınavı'), findsOneWidget);

        // 3. Özel Antrenman: ÖSYM Çeldirici Avı
        expect(find.text('Özel Antrenman'), findsOneWidget);
        expect(find.text('ÖSYM Çeldirici Avı'), findsOneWidget);
        expect(find.text('TUZAK SORULAR'), findsOneWidget);

        // 4. Araçlar & Hızlı Tekrar
        expect(find.text('Araçlar & Hızlı Tekrar'), findsOneWidget);
        expect(find.text('60 Saniyede Doğru / Yanlış'), findsOneWidget);
        expect(find.text('Kavram Eşleştirme'), findsOneWidget);
        expect(find.text('Harita Atölyesi'), findsOneWidget);
      },
    );

    testWidgets(
      'ÖSYM Çeldirici Avı kartına tıklanınca 10 soruluk tuzak sınavı açılır',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1600);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.light,
              home: const Scaffold(body: PracticeHubScreen()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Çeldirici avı kartına dokun
        await tester.tap(find.text('ÖSYM Çeldirici Avı'));
        await tester.pumpAndSettle();

        // QuizScreen ekranının ilgili özel başlıkla açıldığını doğrula
        expect(find.text('ÖSYM Çeldirici Avı (Tuzak Sorular)'), findsOneWidget);
        expect(find.byType(QuizScreen), findsOneWidget);
      },
    );

    testWidgets(
      'Konu testi kartına tıklanınca ders seçici açılır ve ders seçilince LessonTopicsScreen ekranına yönlendirir',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1600);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.light,
              home: const Scaffold(body: PracticeHubScreen()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Konu testi'));
        await tester.pumpAndSettle();

        expect(find.text('Konu Testi İçin Ders Seçin'), findsOneWidget);
        expect(find.text('Tarih'), findsOneWidget);

        await tester.tap(find.text('Tarih'));
        await tester.pumpAndSettle();

        expect(find.text('Tarih Konuları'), findsOneWidget);
      },
    );

    testWidgets(
      'Deneme sınavı kartına tıklanınca deneme paketi seçici açılır ve seçilen deneme başlar',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1600);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.light,
              home: const Scaffold(body: PracticeHubScreen()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Deneme sınavı'));
        await tester.pumpAndSettle();

        // TASK-190: B Grubu'nda yalnızca yayımlanan sabit deneme seçilebilir
        expect(find.text('Deneme Sınavı Seçin'), findsOneWidget);
        expect(find.text('Sınavist KPSS GY-GK Denemesi 1'), findsOneWidget);
        expect(find.text('Genel Kültür Denemesi #1'), findsNothing);
        expect(find.text('Hızlı Mini Deneme'), findsNothing);
        expect(tester.takeException(), isNull);

        await tester.tap(find.text('Sınavist KPSS GY-GK Denemesi 1'));
        await tester.pumpAndSettle();

        // Test ortamında Supabase yoktur: deneme yüklenemeyince bilgi diyaloğu açılır
        expect(find.byType(QuizScreen), findsNothing);
        expect(find.text('Soru Havuzu Hazırlanıyor'), findsOneWidget);
      },
    );

    testWidgets(
      'QuestionRepository.fetchDistractorHuntQuestions çeldirici analizli soruları önceliklendirir',
      (tester) async {
        rootBundle.clear();
        const repo = QuestionRepository();
        final questions = await tester.runAsync(
          () => repo.fetchDistractorHuntQuestions(limit: 10),
        );

        expect(questions, isNotNull);
        expect(questions!.length, 10);
        expect(
          questions.any(
            (q) =>
                q.distractorTrap != null && q.distractorTrap!.trim().isNotEmpty,
          ),
          isTrue,
        );
      },
    );
  });

  group('HomeScreen Akıllı Hatırlatıcılar Testleri', () {
    testWidgets(
      'HomeScreen üzerinde Görev & Durum Hatırlatıcıları 3 madde ile listelenir ve yönlendirir',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1600);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.light,
              home: const Scaffold(body: HomeScreen()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Hatırlatıcı başlığı
        expect(find.text('Hatırlatıcılar'), findsOneWidget);

        // 1. Çalışma Planı satırı
        expect(find.text('Çalışma Planı'), findsOneWidget);
        expect(find.textContaining('çalışma göreviniz var'), findsOneWidget);

        // 2. Seri & Hedef satırı
        expect(find.text('Seri & Hedef'), findsOneWidget);
        expect(
          find.textContaining('serinizi korumak için kalan'),
          findsOneWidget,
        );

        // 3. Hızlı Pratik satırı
        expect(find.text('Hızlı Pratik'), findsOneWidget);
        expect(
          find.text(
            'Yanlış defteri ve tekrar modlarıyla eksiklerinizi kapatın',
          ),
          findsOneWidget,
        );

        // Hızlı Pratik satırına tıklandığında MistakesScreen açılmalı
        await tester.tap(find.text('Hızlı Pratik'));
        await tester.pumpAndSettle();

        expect(find.byType(MistakesScreen), findsOneWidget);
      },
    );

    testWidgets(
      'TASK-162: Çalışma Planı hatırlatıcısına tıklandığında bilgilendirici SnackBar gösterilir',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1600);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.light,
              home: const Scaffold(body: HomeScreen()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Çalışma Planı'));
        await tester.pump();

        expect(find.byType(SnackBar), findsOneWidget);
        expect(find.byType(StudyPlannerScreen), findsNothing);
      },
    );
  });
}
