import 'dart:async';

import 'package:flutter/material.dart';
import 'package:sinavist/app/widgets/startup_splash_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sinavist/app/router.dart';
import 'package:sinavist/app/widgets/app_navigation_bar.dart';
import 'package:sinavist/app/widgets/app_top_bar.dart';
import 'package:sinavist/core/services/notification_service.dart';
import 'package:sinavist/core/utils/responsive_layout.dart';
import 'package:sinavist/features/auth/data/auth_notifier.dart';
import 'package:sinavist/features/exams/presentation/exams_screen.dart';
import 'package:sinavist/features/home/presentation/home_screen.dart';
import 'package:sinavist/features/lessons/presentation/lessons_screen.dart';
import 'package:sinavist/features/mistakes/data/mistake_repository.dart';
import 'package:sinavist/features/onboarding/presentation/onboarding_screen.dart';
import 'package:sinavist/features/practice/presentation/practice_hub_screen.dart';
import 'package:sinavist/features/profile/data/user_preferences_notifier.dart';
import 'package:sinavist/features/profile/presentation/profile_screen.dart';
import 'package:sinavist/features/stats/data/study_stats_notifier.dart';
import 'package:sinavist/features/stats/presentation/stats_screen.dart';
import 'package:sinavist/features/tour/presentation/tour_anchor.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

/// Uygulama kabuğu (shell): ilk açılışta zorunlu kurulum, ardından 6 sekmeli telefon & tablet düzeni.
class AppShell extends ConsumerStatefulWidget {
  final StatefulNavigationShell? navigationShell;

  const AppShell({super.key, this.navigationShell});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell>
    with WidgetsBindingObserver {
  int _fallbackIndex = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_syncSmartReminders());
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_syncSmartReminders());
    }
  }

  Future<void> _syncSmartReminders() async {
    if (!mounted) return;
    try {
      final stats = ref.read(studyStatsProvider);
      final dueMistakes = const MistakeRepository().getDueEntries().length;
      await NotificationService.syncSmartReminders(
        SmartReminderContext(
          dailySolvedToday: stats.effectiveDailySolvedCount(),
          streakDays: stats.streakDays,
          dueMistakesCount: dueMistakes,
        ),
      );
    } catch (_) {}
  }

  static const List<Widget> _pages = [
    HomeScreen(),
    LessonsScreen(),
    PracticeHubScreen(),
    ExamsScreen(),
    StatsScreen(),
    ProfileScreen(),
  ];

  static const List<String> _titles = [
    'Sınavist',
    'Dersler',
    'Pratik',
    'Denemeler',
    'İstatistik',
    'Profil',
  ];

  /// Raydaki ikon vurgusunu altındaki etiketi de kapsayacak kadar büyütür.
  static const EdgeInsets _railAnchorInflate = EdgeInsets.fromLTRB(
    22,
    10,
    22,
    30,
  );

  int get _currentIndex =>
      widget.navigationShell?.currentIndex ?? _fallbackIndex;

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authProvider);

    // 1. Oturum açıldıktan veya açılışta session geri yüklendikten sonra
    // bulut tercihleri ve plan senkronu bitene kadar yönlendirme bekletilir.
    if (authState.isHydrating) {
      return const _CloudHydrationScaffold();
    }

    final hasCompletedOnboarding = ref.watch(
      userPreferencesProvider.select((prefs) => prefs.hasCompletedOnboarding),
    );

    // 3. İlk kez giriş yapan veya bulutta aktif programı olmayan aday için
    // tek seferlik zorunlu kurulum ekranı açılır.
    if (!hasCompletedOnboarding) {
      return const OnboardingScreen(isMandatory: true);
    }

    final index = _currentIndex;
    final content = widget.navigationShell ?? _pages[index];

    void selectTab(int newIndex) {
      if (widget.navigationShell != null) {
        final currentIndex = widget.navigationShell!.currentIndex;
        // Hem çıkılan hem de gidilen sekmenin içindeki imperatif alt sayfaları
        // (LessonTopicsScreen, TopicTestsScreen, QuizHistoryScreen vb.) kök sayfaya sıfırla.
        popBranchToRoot(currentIndex);
        popBranchToRoot(newIndex);
        widget.navigationShell!.goBranch(newIndex, initialLocation: true);
      } else {
        setState(() {
          _fallbackIndex = newIndex;
        });
      }
    }

    final useRail = ResponsiveBreakpoints.usesNavigationRail(context);

    if (!useRail) {
      return Scaffold(
        appBar: AppTopBar(title: _titles[index]),
        body: content,
        bottomNavigationBar: AppNavigationBar(
          selectedIndex: index,
          onDestinationSelected: selectTab,
        ),
      );
    }

    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppTopBar(title: _titles[index]),
      body: Row(
        children: [
          Container(
            decoration: BoxDecoration(
              color: colorScheme.surface,
              border: Border(
                right: BorderSide(
                  color: colorScheme.outlineVariant,
                  width: 1.5,
                ),
              ),
            ),
            child: NavigationRail(
              selectedIndex: index,
              onDestinationSelected: selectTab,
              labelType: NavigationRailLabelType.all,
              backgroundColor: colorScheme.surface,
              indicatorColor: colorScheme.primaryContainer,
              destinations: const [
                NavigationRailDestination(
                  icon: PhosphorIcon(PhosphorIconsRegular.house),
                  selectedIcon: PhosphorIcon(PhosphorIconsFill.house),
                  label: Text('Ana Sayfa'),
                ),
                NavigationRailDestination(
                  icon: TourAnchor(
                    id: TourAnchorIds.navLessons,
                    inflate: _railAnchorInflate,
                    child: PhosphorIcon(PhosphorIconsRegular.books),
                  ),
                  selectedIcon: PhosphorIcon(PhosphorIconsFill.books),
                  label: Text('Dersler'),
                ),
                NavigationRailDestination(
                  icon: TourAnchor(
                    id: TourAnchorIds.navPractice,
                    inflate: _railAnchorInflate,
                    child: PhosphorIcon(PhosphorIconsRegular.target),
                  ),
                  selectedIcon: PhosphorIcon(PhosphorIconsFill.target),
                  label: Text('Pratik'),
                ),
                NavigationRailDestination(
                  icon: TourAnchor(
                    id: TourAnchorIds.navExams,
                    inflate: _railAnchorInflate,
                    child: PhosphorIcon(PhosphorIconsRegular.timer),
                  ),
                  selectedIcon: PhosphorIcon(PhosphorIconsFill.timer),
                  label: Text('Denemeler'),
                ),
                NavigationRailDestination(
                  icon: TourAnchor(
                    id: TourAnchorIds.navStats,
                    inflate: _railAnchorInflate,
                    child: PhosphorIcon(PhosphorIconsRegular.chartBar),
                  ),
                  selectedIcon: PhosphorIcon(PhosphorIconsFill.chartBar),
                  label: Text('İstatistik'),
                ),
                NavigationRailDestination(
                  icon: PhosphorIcon(PhosphorIconsRegular.userCircle),
                  selectedIcon: PhosphorIcon(PhosphorIconsFill.userCircle),
                  label: Text('Profil'),
                ),
              ],
            ),
          ),
          Expanded(child: content),
        ],
      ),
    );
  }
}

/// Bulut tercihleri ve günlük plan senkronize edilirken gösterilen bekleme ekranı.
///
/// Açılıştaki dönen maskot ekranının aynısı (aynı koyu zemin); senkron bu ekran
/// açıkken sürer ve bitince yönlendirme devam eder.
///
/// Web/Angular karşılığı: AppInitializer / Route Resolve Loading View.
class _CloudHydrationScaffold extends StatelessWidget {
  const _CloudHydrationScaffold();

  @override
  Widget build(BuildContext context) {
    return const StartupSplashScreen(
      progress: 0.0,
      indeterminate: true,
      statusText: 'Verileriniz senkronize ediliyor...',
      detailText: 'Günlük çalışma planınız ve ilerlemeniz hazırlanıyor.',
    );
  }
}
