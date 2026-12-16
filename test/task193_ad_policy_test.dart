import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sinavist/app/widgets/app_top_bar.dart';
import 'package:sinavist/core/services/ad_policy.dart';
import 'package:sinavist/core/services/ad_policy_notifier.dart';
import 'package:sinavist/core/services/ad_service.dart';
import 'package:sinavist/features/profile/data/user_preferences_notifier.dart';
import 'package:sinavist/features/profile/presentation/paywall_screen.dart';
import 'package:sinavist/features/profile/presentation/profile_screen.dart';
import 'package:sinavist/features/stats/data/study_stats_notifier.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    AdService.resetForTest();
  });

  tearDown(AdService.resetForTest);

  group('TASK-193: Kademeli Reklam Politikası Mobil Entegrasyon Testleri', () {
    testWidgets(
      'Balayı (1. gün) kota dolunca reklamsız hoş geldin hediyesi (+20 soru) sunulur ve alınabilir',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final container = ProviderContainer();
        addTearDown(container.dispose);

        // 30 soru çözülmüş (kota dolu) sahte durum
        final statsNotifier = container.read(studyStatsProvider.notifier);
        for (var i = 0; i < 30; i++) {
          statsNotifier.recordAnswer(lesson: 'Tarih', isCorrect: true);
        }

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(home: PaywallScreen(isQuotaGate: true)),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.text(
            'Yeni başladığınız için bugünlük hediyemiz: 20 soru daha, reklamsız.',
          ),
          findsOneWidget,
        );
        expect(find.text('Hediyeni al: +20 soru'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('paywall_rewarded_ad_button')),
          findsNothing,
        );

        await tester.tap(
          find.byKey(const ValueKey('paywall_welcome_gift_button')),
        );
        await tester.pumpAndSettle();

        expect(
          container.read(userPreferencesProvider).effectiveDailyFreeLimit(),
          equals(50),
        );
        expect(
          container.read(adPolicyProvider).adState.welcomeGiftCount,
          equals(1),
        );
        expect(
          container.read(adPolicyProvider).adState.welcomeGiftClaimed,
          isFalse,
        );

        // 2. ve 3. reklamsız hediyeler de alınabilir (toplam 90 soru);
        // 90 soru sonrası ödüllü reklam (Seçenek A) devreye girer.
        await container.read(adPolicyProvider.notifier).claimWelcomeGift();
        expect(
          container.read(userPreferencesProvider).effectiveDailyFreeLimit(),
          equals(70),
        );
        await container.read(adPolicyProvider.notifier).claimWelcomeGift();
        expect(
          container.read(userPreferencesProvider).effectiveDailyFreeLimit(),
          equals(90),
        );
        expect(
          container.read(adPolicyProvider).adState.welcomeGiftCount,
          equals(3),
        );
        expect(
          container.read(adPolicyProvider).adState.welcomeGiftClaimed,
          isTrue,
        );
        final decisionAt90 = container
            .read(adPolicyProvider.notifier)
            .evaluate(isPro: false, dailySolved: 90, dailyFreeLimit: 90);
        expect(decisionAt90.quotaOffer, equals(QuotaOffer.rewarded));
        expect(decisionAt90.welcomeGiftRemaining, equals(0));
        expect(decisionAt90.rewardedRemaining, equals(5));
      },
    );

    testWidgets(
      'Alışma (4. gün) kota ilk kez dolunca tek seferlik balayı bitiş kartı ve ödüllü reklam teklifi görünür',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final container = ProviderContainer();
        addTearDown(container.dispose);

        final today = AdPolicyNotifier.turkeyTodayYmd();
        container
            .read(adPolicyProvider.notifier)
            .applyServerResponse(
              adStateJson: {
                'first_active_date': '2026-11-01',
                'active_days': 4,
                'last_active_date': today,
                'ad_day': today,
                'welcome_gift_claimed': false,
                'rewarded_today': 2,
              },
            );

        final statsNotifier = container.read(studyStatsProvider.notifier);
        for (var i = 0; i < 30; i++) {
          statsNotifier.recordAnswer(lesson: 'Tarih', isCorrect: true);
        }

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(home: PaywallScreen(isQuotaGate: true)),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('paywall_warmup_notice_card')),
          findsOneWidget,
        );
        expect(
          find.text(
            'Bugünkü 30 ücretsiz sorunuzu bitirdiniz. Kısa bir reklamla 20 soru daha çözebilirsiniz.',
          ),
          findsOneWidget,
        );
        expect(find.text('Bugün 3 hakkınız kaldı'), findsOneWidget);
        expect(find.text('Kısa reklam izle (+20 soru)'), findsOneWidget);
        expect(container.read(adPolicyProvider).warmupNoticeSeen, isTrue);
      },
    );

    testWidgets(
      'Reklam yüklü değilse buton pasif "Şu an reklam bulunamadı" gösterir; UMP rızası yoksa pro_only görünür',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final container = ProviderContainer();
        addTearDown(container.dispose);

        final today = AdPolicyNotifier.turkeyTodayYmd();
        container
            .read(adPolicyProvider.notifier)
            .applyServerResponse(
              adStateJson: {
                'first_active_date': '2026-11-01',
                'active_days': 5,
                'last_active_date': today,
                'ad_day': today,
                'rewarded_today': 0,
              },
            );

        final statsNotifier = container.read(studyStatsProvider.notifier);
        for (var i = 0; i < 30; i++) {
          statsNotifier.recordAnswer(lesson: 'Tarih', isCorrect: true);
        }

        // 1) Reklam yüklü değil
        AdService.setRewardedUnavailableForTest(true);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(home: PaywallScreen(isQuotaGate: true)),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Şu an reklam bulunamadı'), findsOneWidget);
        final btn = tester.widget<FilledButton>(
          find.byKey(const ValueKey('paywall_rewarded_ad_button')),
        );
        expect(btn.onPressed, isNull);

        // 2) UMP rızası yok → pro_only
        AdService.setRewardedUnavailableForTest(false);
        AdService.setCanRequestAdsForTest(false);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              home: PaywallScreen(key: UniqueKey(), isQuotaGate: true),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.text(
            'Bugünlük ücretsiz haklarınız bitti. Yarın 30 yeni soru sizi bekliyor.',
          ),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('paywall_rewarded_ad_button')),
          findsNothing,
        );
      },
    );

    test('Oturum kapatma cihaz yüksek su işaretini (sinavist_device_ad_state) sıfırlamaz; yeni hesap balayını yeniden başlatamaz', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final today = AdPolicyNotifier.turkeyTodayYmd();
      final notifier = container.read(adPolicyProvider.notifier);
      notifier.applyServerResponse(
        adStateJson: {
          'first_active_date': '2026-11-01',
          'active_days': 6,
          'last_active_date': today,
          'ad_day': today,
        },
      );

      // Oturumu kapat: hesap reklam durumu sıfırlanır ama cihaz yüksek su işareti kalır
      notifier.resetForSignOut();

      final decision = notifier.evaluate(
        isPro: false,
        dailySolved: 30,
        dailyFreeLimit: 30,
      );
      expect(decision.phase, equals(AdPhase.warmup));
      expect(decision.quotaOffer, equals(QuotaOffer.rewarded));
    });

    testWidgets(
      'Profil > Hukuki & Gizlilik altında "Uygunsuz bir reklam bildir" (destek@sinavist.com.tr) görünür',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          const ProviderScope(child: MaterialApp(home: ProfileScreen())),
        );
        await tester.pumpAndSettle();

        final tile = find.byKey(const ValueKey('profile_report_ad_tile'));
        await tester.scrollUntilVisible(
          tile,
          300,
          scrollable: find.byType(Scrollable).first,
        );
        expect(tile, findsOneWidget);
        expect(find.text('Uygunsuz bir reklam bildir'), findsOneWidget);
        expect(find.text('destek@sinavist.com.tr'), findsOneWidget);
      },
    );

    testWidgets(
      'AppTopBar ücretsiz kullanıcıda kalan soru hakkını, PRO kullanıcıda ∞ gösterir',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final container = ProviderContainer();
        addTearDown(container.dispose);

        final statsNotifier = container.read(studyStatsProvider.notifier);
        for (var i = 0; i < 8; i++) {
          statsNotifier.recordAnswer(lesson: 'Tarih', isCorrect: true);
        }

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(
              home: Scaffold(appBar: AppTopBar()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('top_bar_quota_badge')), findsOneWidget);
        expect(find.text('22'), findsOneWidget);
        expect(find.text('∞'), findsNothing);

        // PRO olunca sonsuz işareti görünür
        container.read(userPreferencesProvider.notifier).upgradeToPro();
        await tester.pumpAndSettle();

        expect(find.text('∞'), findsOneWidget);
        expect(find.text('22'), findsNothing);
      },
    );

    testWidgets(
      'Ödüllü reklam izlenince +20 soru hakkı tanımlanır ve kutlama animasyonu görünür',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final container = ProviderContainer();
        addTearDown(container.dispose);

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

        final statsNotifier = container.read(studyStatsProvider.notifier);
        for (var i = 0; i < 30; i++) {
          statsNotifier.recordAnswer(lesson: 'Tarih', isCorrect: true);
        }

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(home: PaywallScreen(isQuotaGate: true)),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const ValueKey('paywall_rewarded_ad_button')),
        );
        // Mock reklam 100ms + kutlama animasyonu ortası
        await tester.pump(const Duration(milliseconds: 250));
        await tester.pump(const Duration(milliseconds: 250));

        expect(
          find.byKey(const ValueKey('quota_reward_celebration_dialog')),
          findsOneWidget,
        );
        expect(find.text('Soru Hakkı Kazandınız!'), findsOneWidget);

        // Animasyon tamamlanıp kapanır ve +20 hak tanımlanmış olur
        await tester.pumpAndSettle();
        expect(
          container.read(userPreferencesProvider).effectiveDailyFreeLimit(),
          equals(50),
        );
        expect(
          container.read(adPolicyProvider).adState.rewardedToday,
          equals(1),
        );
      },
    );

    test(
      'Bilgi kartı/oyunlar günlük soru kotasını tüketmez ve kota aşımı sonrası +20 ödül tam 20 hak verir',
      () async {
        final container = ProviderContainer();
        addTearDown(container.dispose);

        final statsNotifier = container.read(studyStatsProvider.notifier);
        // 27 gerçek soru çözülsün (3 hak kaldı)
        for (var i = 0; i < 27; i++) {
          statsNotifier.recordAnswer(lesson: 'Tarih', isCorrect: true);
        }
        expect(
          container.read(studyStatsProvider).effectiveDailySolvedCount(),
          equals(27),
        );

        // 10 bilgi kartı / oyun cevabı kotayı düşürmemeli
        for (var i = 0; i < 10; i++) {
          statsNotifier.recordAnswer(
            lesson: 'Tarih',
            isCorrect: true,
            excludeFromLessonMastery: true,
            countsTowardDailyQuota: false,
          );
        }
        expect(
          container.read(studyStatsProvider).effectiveDailySolvedCount(),
          equals(27),
        );

        // Varsayalım eski bir oturumdan kota aşımı oluştu (dailySolved = 45, limit = 30)
        for (var i = 0; i < 18; i++) {
          statsNotifier.recordAnswer(lesson: 'Tarih', isCorrect: true);
        }
        expect(
          container.read(studyStatsProvider).effectiveDailySolvedCount(),
          equals(45),
        );

        // +20 ödüllü reklam alınınca kalan hak eksilmeden tam 20 olmalı (50 - 30 = 20)
        await container.read(adPolicyProvider.notifier).claimAdReward();
        final newLimit = container
            .read(userPreferencesProvider)
            .effectiveDailyFreeLimit();
        final newSolved = container
            .read(studyStatsProvider)
            .effectiveDailySolvedCount();
        expect(newLimit, equals(50));
        expect(newSolved, equals(30));
        expect(newLimit - newSolved, equals(20));
      },
    );
  });
}
