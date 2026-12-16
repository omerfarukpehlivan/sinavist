import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sinavist/app/widgets/app_top_bar.dart';
import 'package:sinavist/core/theme/app_spacing.dart';
import 'package:sinavist/features/exams/presentation/exams_screen.dart';
import 'package:sinavist/features/home/presentation/home_screen.dart';
import 'package:sinavist/features/lessons/presentation/lessons_screen.dart';
import 'package:sinavist/features/profile/presentation/profile_screen.dart';
import 'package:sinavist/features/stats/presentation/stats_screen.dart';
import 'package:sinavist/shared/widgets/tactile_card.dart';
import 'package:sinavist/shared/widgets/tugrul_avatar.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AppSpacing Design Token Birim Testleri', () {
    test('Temel scalar token değerleri 8pt/4pt mimarisine uygun olmalı', () {
      expect(AppSpacing.xxs, equals(4.0));
      expect(AppSpacing.xs, equals(8.0));
      expect(AppSpacing.sm, equals(12.0));
      expect(AppSpacing.md, equals(16.0));
      expect(AppSpacing.lg, equals(20.0));
      expect(AppSpacing.xl, equals(24.0));
      expect(AppSpacing.xxl, equals(32.0));
    });

    test('Kart ve konteyner dolgu token değerleri doğru olmalı', () {
      expect(AppSpacing.cardPadding, equals(const EdgeInsets.all(16.0)));
      expect(AppSpacing.cardPaddingCompact, equals(const EdgeInsets.all(12.0)));
      expect(
        AppSpacing.cardMarginBottom,
        equals(const EdgeInsets.only(bottom: 12.0)),
      );
    });

    test(
      'Dikey ve yatay gap SizedBox boyutları token değerleriyle eşleşmeli',
      () {
        expect(AppSpacing.gapXs.height, equals(8.0));
        expect(AppSpacing.gapSm.height, equals(12.0));
        expect(AppSpacing.gapMd.height, equals(16.0));
        expect(AppSpacing.gapLg.height, equals(20.0));
        expect(AppSpacing.gapXl.height, equals(24.0));
        expect(AppSpacing.gapXxl.height, equals(32.0));

        expect(AppSpacing.gapHorizontalXs.width, equals(8.0));
        expect(AppSpacing.gapHorizontalSm.width, equals(12.0));
        expect(AppSpacing.gapHorizontalMd.width, equals(16.0));
        expect(AppSpacing.gapHorizontalLg.width, equals(20.0));
      },
    );
  });

  group('AppSpacing.pagePadding Zero-Shift Testleri', () {
    testWidgets(
      'Kompakt ekranda (360x640) dikey 16px, yatay 12px dolgu vermeli',
      (tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) {
                final padding = AppSpacing.pagePadding(context);
                expect(padding.left, equals(12.0));
                expect(padding.right, equals(12.0));
                expect(padding.top, equals(16.0));
                expect(padding.bottom, equals(16.0));
                return const SizedBox();
              },
            ),
          ),
        );
      },
    );

    testWidgets(
      'Standart ekranda (400x850) dikey 16px, yatay 16px dolgu vermeli',
      (tester) async {
        tester.view.physicalSize = const Size(400, 850);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) {
                final padding = AppSpacing.pagePadding(context);
                expect(padding.left, equals(16.0));
                expect(padding.right, equals(16.0));
                expect(padding.top, equals(16.0));
                expect(padding.bottom, equals(16.0));
                return const SizedBox();
              },
            ),
          ),
        );
      },
    );

    testWidgets('Tablette (800x1280) dikey 16px, yatay 24px dolgu vermeli', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 1280);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              final padding = AppSpacing.pagePadding(context);
              expect(padding.left, equals(24.0));
              expect(padding.right, equals(24.0));
              expect(padding.top, equals(16.0));
              expect(padding.bottom, equals(16.0));
              return const SizedBox();
            },
          ),
        ),
      );
    });
  });

  group('5 Ana Tab Ekranı Zero Overflow & Spacing Render Testleri', () {
    testWidgets(
      'HomeScreen AppSpacing ile hatasız ve taşmasız render edilmeli',
      (tester) async {
        await tester.pumpWidget(
          const ProviderScope(
            child: MaterialApp(home: Scaffold(body: HomeScreen())),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('home_greeting')), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'LessonsScreen AppSpacing ile hatasız ve taşmasız render edilmeli',
      (tester) async {
        await tester.pumpWidget(
          const ProviderScope(
            child: MaterialApp(home: Scaffold(body: LessonsScreen())),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.text('KPSS Genel Kültür & Genel Yetenek (120 Soru)'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'ExamsScreen AppSpacing ile hatasız ve taşmasız render edilmeli',
      (tester) async {
        await tester.pumpWidget(
          const ProviderScope(
            child: MaterialApp(home: Scaffold(body: ExamsScreen())),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Deneme sınavları'), findsOneWidget);
        expect(find.text('Sınav düzeni'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'StatsScreen AppSpacing ile hatasız ve taşmasız render edilmeli',
      (tester) async {
        await tester.pumpWidget(
          const ProviderScope(
            child: MaterialApp(home: Scaffold(body: StatsScreen())),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('İstatistiklerin'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'ProfileScreen AppSpacing ile hatasız ve taşmasız render edilmeli',
      (tester) async {
        await tester.pumpWidget(
          const ProviderScope(
            child: MaterialApp(home: Scaffold(body: ProfileScreen())),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Profilin'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('TASK-74 Dikey Hizalama & Kenar Kılavuz Çizgisi Testleri', () {
    testWidgets(
      'Standart telefonda (390x844) AppTopBar sol TugrulAvatar amblemi ve sağ kota rozeti, gövdedeki ilk TactileCard ile milimetrik hizada (16px) olmalı',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.pumpWidget(
          const ProviderScope(
            child: MaterialApp(
              home: Scaffold(
                appBar: AppTopBar(title: 'Ana Sayfa'),
                body: HomeScreen(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. AppTopBar sol TugrulAvatar ambleminin sol başlangıç X koordinatı 16.0 olmalı
        final emblemFinder = find
            .descendant(
              of: find.byType(AppTopBar),
              matching: find.byType(TugrulAvatar),
            )
            .first;
        final emblemTopLeft = tester.getTopLeft(emblemFinder);
        expect(emblemTopLeft.dx, equals(16.0));

        // 2. AppTopBar'da PRO rozeti bulunmamalı, sağ kota rozetinin sağ bitişi 390.0 - 16.0 = 374.0 olmalı
        expect(
          find.descendant(
            of: find.byType(AppTopBar),
            matching: find.text('PRO'),
          ),
          findsNothing,
        );
        final quotaBadgeFinder = find.byKey(
          const ValueKey('top_bar_quota_badge'),
        );
        expect(quotaBadgeFinder, findsOneWidget);
        final quotaTopRight = tester.getTopRight(quotaBadgeFinder);
        expect(quotaTopRight.dx, equals(374.0));

        // 3. Gövdedeki ilk ana bloğun sol başlangıç X koordinatı 16.0 ve sağ bitişi 374.0 olmalı
        final heroFinder = find
            .descendant(
              of: find.byType(HomeScreen),
              matching: find.byType(TactileCard),
            )
            .first;
        final heroTopLeft = tester.getTopLeft(heroFinder);
        final heroTopRight = tester.getTopRight(heroFinder);
        expect(heroTopLeft.dx, equals(16.0));
        expect(heroTopRight.dx, equals(374.0));

        expect(tester.takeException(), isNull);
      },
    );
  });
}
