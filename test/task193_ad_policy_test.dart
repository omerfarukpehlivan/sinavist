import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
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
          container.read(adPolicyProvider).adState.welcomeGiftClaimed,
          isTrue,
        );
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
  });
}
