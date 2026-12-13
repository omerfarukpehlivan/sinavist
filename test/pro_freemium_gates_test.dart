import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sinavist/core/services/ad_policy_notifier.dart';
import 'package:sinavist/features/exams/data/models/mock_exam_blueprint.dart';
import 'package:sinavist/features/exams/presentation/exams_screen.dart';
import 'package:sinavist/features/mistakes/data/mistake_repository.dart';
import 'package:sinavist/features/mistakes/presentation/mistakes_screen.dart';
import 'package:sinavist/features/profile/data/user_preferences_notifier.dart';
import 'package:sinavist/features/profile/presentation/paywall_screen.dart';
import 'package:sinavist/features/quiz/data/models/question.dart';
import 'package:sinavist/features/quiz/data/question_repository.dart';
import 'package:sinavist/features/quiz/presentation/quiz_screen.dart';
import 'package:sinavist/features/stats/data/study_stats_notifier.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Sabit denemeyi (TASK-190) Supabase yerine bellekten döndüren sahte depo.
class _FakeQuestionRepository extends QuestionRepository {
  const _FakeQuestionRepository();

  @override
  Future<GeneratedBlueprintExam> fetchFixedMockExam(
    MockExamBlueprint blueprint,
  ) async {
    final questions = <Question>[];
    final ranges = <BlueprintSectionRange>[];
    for (final section in blueprint.sections) {
      final start = questions.length;
      for (var i = 0; i < section.questionCount; i++) {
        questions.add(
          Question(
            id: '${section.id}_$i',
            lesson: section.lesson,
            topic: 'Genel',
            text: '${section.title} Soru ${i + 1}',
            options: const ['A', 'B', 'C', 'D', 'E'],
            correctIndex: 0,
            explanation: 'Açıklama',
          ),
        );
      }
      ranges.add(
        BlueprintSectionRange(
          section: section,
          startIndex: start,
          endIndex: questions.length,
        ),
      );
    }
    return GeneratedBlueprintExam(
      blueprint: blueprint,
      questions: questions,
      sectionRanges: ranges,
    );
  }
}

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
  });

  group('Sınavist PRO: Cömert Temel Deneyim + Güçlü 4 PRO Ayrıcalığı Testleri', () {
    testWidgets(
      'KAPI 1: Günlük limit (30 soru) dolduğunda PaywallScreen açılmalı ve ödüllü reklamla +20 soru hakkı kazanılabilmeli',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final container = ProviderContainer();
        addTearDown(container.dispose);

        // Alışma fazı (4. aktif gün): balayı sonrası kota dolunca ödüllü reklam sunulur (TASK-193)
        final today = AdPolicyNotifier.turkeyTodayYmd();
        container
            .read(adPolicyProvider.notifier)
            .applyServerResponse(
              adStateJson: {
                'first_active_date': '2026-11-01',
                'active_days': 4,
                'last_active_date': today,
                'ad_day': today,
                'rewarded_today': 0,
              },
            );

        // Kullanıcı 30 soruluk limite ulaştı
        for (var i = 0; i < 30; i++) {
          container
              .read(studyStatsProvider.notifier)
              .recordAnswer(lesson: 'Tarih', isCorrect: true);
        }

        expect(
          container.read(studyStatsProvider).dailySolvedCount,
          greaterThanOrEqualTo(30),
        );
        expect(container.read(userPreferencesProvider).isPro, isFalse);

        // PaywallScreen'i doğrudan açıp ödüllü reklam butonunu test et
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(home: PaywallScreen(isQuotaGate: true)),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Sınavist PRO'), findsOneWidget);
        expect(find.text('Kısa reklam izle (+20 soru)'), findsOneWidget);

        // Ödüllü reklama tıkla
        final adButton = find.byKey(
          const ValueKey('paywall_rewarded_ad_button'),
        );
        expect(adButton, findsOneWidget);
        await tester.tap(adButton);
        await tester.pumpAndSettle();

        // Limit 30'dan 50'ye yükselmeli
        expect(
          container.read(userPreferencesProvider).dailyFreeQuestionLimit,
          equals(50),
        );
      },
    );

    for (final isPro in [false, true]) {
      testWidgets(
        'KAPI 2 (TASK-190): Sabit 120 soruluk deneme ${isPro ? 'PRO' : 'ücretsiz'} kullanıcıda kilitsiz açılmalı',
        (WidgetTester tester) async {
          tester.view.physicalSize = const Size(1080, 2400);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(() {
            tester.view.resetPhysicalSize();
            tester.view.resetDevicePixelRatio();
          });

          final container = ProviderContainer(
            overrides: [
              questionRepositoryProvider.overrideWithValue(
                const _FakeQuestionRepository(),
              ),
            ],
          );
          addTearDown(container.dispose);
          if (isPro) {
            container.read(userPreferencesProvider.notifier).upgradeToPro();
          }

          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: container,
              child: const MaterialApp(home: Scaffold(body: ExamsScreen())),
            ),
          );

          const title = 'Sınavist KPSS GY-GK Denemesi 1';
          expect(find.text('Yayımlanan Denemeler'), findsOneWidget);
          expect(find.text(title), findsOneWidget);
          // Eski dinamik paketler listelenmez.
          expect(find.text('Hazır Deneme Paketleri'), findsNothing);
          expect(find.textContaining('Genel Kültür Bölümü'), findsNothing);
          expect(find.text('PRO ile Başlat'), findsNothing);

          await tester.tap(find.text(title));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));

          expect(find.byType(PaywallScreen), findsNothing);
          expect(find.byType(QuizScreen), findsOneWidget);
          expect(
            find.descendant(
              of: find.byType(QuizScreen),
              matching: find.text(title),
            ),
            findsOneWidget,
          );
        },
      );
    }

    testWidgets(
      'KAPI 3: Çevrimdışı indirme butonuna basan ücretsiz kullanıcıya PaywallScreen açılmalı',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final container = ProviderContainer(
          overrides: [
            questionRepositoryProvider.overrideWithValue(
              const _FakeQuestionRepository(),
            ),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(home: Scaffold(body: ExamsScreen())),
          ),
        );

        // İlk denemedeki indirme butonunu bul ve tıkla
        final downloadButtons = find.byTooltip('Çevrimdışı İndir');
        expect(downloadButtons, findsWidgets);

        await tester.tap(downloadButtons.first);
        await tester.pumpAndSettle();

        // PaywallScreen açılmalı
        expect(find.byType(PaywallScreen), findsOneWidget);
        expect(
          find.text(
            'Çevrimdışı soru ve deneme indirme özelliği Sınavist PRO üyelerine özeldir.',
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'KAPI 4: Yanlış Defterinde sorular ücretsiz incelenebilmeli; Akıllı test üretici butonuna basınca Paywall açılmalı',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        const mistakeRepo = MistakeRepository();
        mistakeRepo.clearForTest();
        addTearDown(mistakeRepo.clearForTest);

        const testMistake = Question(
          id: 'mistake_tar_1',
          lesson: 'Tarih',
          topic: 'İlk Türk Devletleri',
          text: 'Göktürkler hakkında hangisi doğrudur?',
          options: ['A', 'B', 'C', 'D', 'E'],
          correctIndex: 0,
          explanation: 'Göktürkler Orhun Kitabelerini bırakmıştır.',
          distractorTrap:
              'Uygurlar ile Göktürkler alfabe konusunda karıştırılır.',
        );
        mistakeRepo.addMistake(testMistake);

        final container = ProviderContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(
              home: MistakesScreen(mistakeRepository: mistakeRepo),
            ),
          ),
        );

        // Soru ve çeldirici tuzağı ücretsiz görüntülenebilir (Cömert temel)
        expect(
          find.text('Göktürkler hakkında hangisi doğrudur?'),
          findsOneWidget,
        );
        expect(find.text('ÖSYM Çeldirici Tuzağı:'), findsOneWidget);

        // Ancak akıllı test üretimi PRO kapısına bağlıdır
        expect(
          find.text('Yanlışlarımdan Özel Test Üret (PRO)'),
          findsOneWidget,
        );

        await tester.tap(find.text('Yanlışlarımdan Özel Test Üret (PRO)'));
        await tester.pumpAndSettle();

        // PaywallScreen açılmalı
        expect(find.byType(PaywallScreen), findsOneWidget);
        expect(
          find.text(
            'Akıllı Yanlış Defteri Test Üretici: Yanlış yaptığınız sorulardan özel testler üretip çözmek Sınavist PRO üyelerine özeldir.',
          ),
          findsOneWidget,
        );
      },
    );
  });
}
