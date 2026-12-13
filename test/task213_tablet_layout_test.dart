import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sinavist/app/app_shell.dart';
import 'package:sinavist/app/theme.dart';
import 'package:sinavist/core/services/ad_service.dart';
import 'package:sinavist/core/services/purchase_service.dart';
import 'package:sinavist/core/utils/responsive_layout.dart';
import 'package:sinavist/features/exams/presentation/exams_screen.dart';
import 'package:sinavist/features/home/presentation/home_screen.dart';
import 'package:sinavist/features/lessons/presentation/lessons_screen.dart';
import 'package:sinavist/features/practice/presentation/practice_hub_screen.dart';
import 'package:sinavist/features/profile/data/user_preferences_notifier.dart';
import 'package:sinavist/features/stats/presentation/stats_screen.dart';
import 'package:sinavist/shared/widgets/responsive_grid.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _tabletSizes = <String, Size>{
  '7inch_portrait_600x960': Size(600, 960),
  '7inch_landscape_960x600': Size(960, 600),
  '10inch_portrait_800x1280': Size(800, 1280),
  '10inch_landscape_1280x800': Size(1280, 800),
  '10inch_hd_1920x1080': Size(1920, 1080),
};

Future<void> _pumpWithSize(
  WidgetTester tester, {
  required Size size,
  required Widget home,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        initialUserPreferencesProvider.overrideWithValue(
          const UserPreferencesState(hasCompletedOnboarding: true),
        ),
      ],
      child: MaterialApp(theme: AppTheme.light, home: home),
    ),
  );
  await tester.pump(const Duration(milliseconds: 250));
  await tester.pump(const Duration(milliseconds: 250));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PurchaseService.resetForTest();
    AdService.resetForTest();
  });

  tearDown(() {
    PurchaseService.resetForTest();
    AdService.resetForTest();
  });

  group('TASK-213: 7" & 10" Tablet Kırılım Değerleri', () {
    testWidgets('7" ve 10" tablet boyutlarında kırılım yardımcıları doğru döner', (
      tester,
    ) async {
      // 7" dikey (600x960)
      await _pumpWithSize(
        tester,
        size: const Size(600, 960),
        home: Builder(
          builder: (context) {
            expect(ResponsiveBreakpoints.isTablet(context), isTrue);
            expect(ResponsiveBreakpoints.isWideTablet(context), isFalse);
            expect(ResponsiveBreakpoints.isLargeTablet(context), isFalse);
            expect(ResponsiveBreakpoints.usesNavigationRail(context), isFalse);
            expect(ResponsiveBreakpoints.horizontalPadding(context), 20.0);
            expect(ResponsiveBreakpoints.maxContentWidth(context), 840.0);
            expect(ResponsiveBreakpoints.gridColumns(context), 2);
            return const SizedBox();
          },
        ),
      );

      // 7" yatay (960x600)
      await _pumpWithSize(
        tester,
        size: const Size(960, 600),
        home: Builder(
          builder: (context) {
            expect(ResponsiveBreakpoints.isTablet(context), isTrue);
            expect(ResponsiveBreakpoints.isCompact(context), isFalse);
            expect(ResponsiveBreakpoints.isWideTablet(context), isTrue);
            expect(ResponsiveBreakpoints.isLargeTablet(context), isFalse);
            expect(ResponsiveBreakpoints.usesNavigationRail(context), isTrue);
            expect(ResponsiveBreakpoints.horizontalPadding(context), 24.0);
            expect(ResponsiveBreakpoints.maxContentWidth(context), 1040.0);
            expect(ResponsiveBreakpoints.gridColumns(context), 2);
            return const SizedBox();
          },
        ),
      );

      // 10" dikey (800x1280)
      await _pumpWithSize(
        tester,
        size: const Size(800, 1280),
        home: Builder(
          builder: (context) {
            expect(ResponsiveBreakpoints.isTablet(context), isTrue);
            expect(ResponsiveBreakpoints.isWideTablet(context), isFalse);
            expect(ResponsiveBreakpoints.usesNavigationRail(context), isFalse);
            expect(ResponsiveBreakpoints.horizontalPadding(context), 24.0);
            expect(ResponsiveBreakpoints.maxContentWidth(context), 840.0);
            expect(ResponsiveBreakpoints.gridColumns(context), 2);
            return const SizedBox();
          },
        ),
      );

      // 10" yatay (1280x800)
      await _pumpWithSize(
        tester,
        size: const Size(1280, 800),
        home: Builder(
          builder: (context) {
            expect(ResponsiveBreakpoints.isWideTablet(context), isTrue);
            expect(ResponsiveBreakpoints.isLargeTablet(context), isTrue);
            expect(ResponsiveBreakpoints.usesNavigationRail(context), isTrue);
            expect(ResponsiveBreakpoints.horizontalPadding(context), 28.0);
            expect(ResponsiveBreakpoints.maxContentWidth(context), 1240.0);
            expect(ResponsiveBreakpoints.gridColumns(context), 3);
            return const SizedBox();
          },
        ),
      );

      // 10" HD (1920x1080)
      await _pumpWithSize(
        tester,
        size: const Size(1920, 1080),
        home: Builder(
          builder: (context) {
            expect(ResponsiveBreakpoints.isWideTablet(context), isTrue);
            expect(ResponsiveBreakpoints.isLargeTablet(context), isTrue);
            expect(ResponsiveBreakpoints.maxContentWidth(context), 1380.0);
            expect(ResponsiveBreakpoints.gridColumns(context), 3);
            return const SizedBox();
          },
        ),
      );
    });
  });

  group('TASK-213: 7" & 10" Tablet Ana Sekmeler Taşma & Sütun Testleri', () {
    for (final entry in _tabletSizes.entries) {
      final label = entry.key;
      final size = entry.value;
      final expectedGridCols = size.width >= 1200 ? 3 : 2;

      testWidgets('AppShell + HomeScreen taşma üretmez ($label)', (
        tester,
      ) async {
        await _pumpWithSize(tester, size: size, home: const AppShell());
        expect(find.byType(HomeScreen), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('LessonsScreen $expectedGridCols sütun ve taşmasız ($label)', (
        tester,
      ) async {
        await _pumpWithSize(
          tester,
          size: size,
          home: const Scaffold(body: LessonsScreen()),
        );
        final grid = tester.widget<ResponsiveGrid>(
          find.byType(ResponsiveGrid).first,
        );
        expect(grid.columns, equals(expectedGridCols));
        expect(tester.takeException(), isNull);
      });

      testWidgets('PracticeHubScreen 2 sütun araçlar ve taşmasız ($label)', (
        tester,
      ) async {
        await _pumpWithSize(
          tester,
          size: size,
          home: const Scaffold(body: PracticeHubScreen()),
        );
        await tester.scrollUntilVisible(
          find.byType(ResponsiveGrid),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        final grid = tester.widget<ResponsiveGrid>(
          find.byType(ResponsiveGrid).first,
        );
        expect(grid.columns, equals(2));
        expect(tester.takeException(), isNull);
      });

      testWidgets('ExamsScreen $expectedGridCols sütun ve taşmasız ($label)', (
        tester,
      ) async {
        await _pumpWithSize(
          tester,
          size: size,
          home: const Scaffold(body: ExamsScreen()),
        );
        final grid = tester.widget<ResponsiveGrid>(
          find.byType(ResponsiveGrid).first,
        );
        expect(grid.columns, equals(expectedGridCols));
        expect(tester.takeException(), isNull);
      });

      testWidgets('StatsScreen taşma üretmez ($label)', (tester) async {
        await _pumpWithSize(
          tester,
          size: size,
          home: const Scaffold(body: StatsScreen()),
        );
        expect(find.byType(StatsScreen), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });
}
