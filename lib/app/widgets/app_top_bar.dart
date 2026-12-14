import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sinavist/core/utils/responsive_layout.dart';
import 'package:sinavist/features/profile/data/user_preferences_notifier.dart';
import 'package:sinavist/features/profile/presentation/paywall_screen.dart';
import 'package:sinavist/features/stats/data/study_stats_notifier.dart';
import 'package:sinavist/features/tour/presentation/tour_anchor.dart';
import 'package:sinavist/shared/widgets/tugrul_avatar.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

/// Uygulamanın marka imzalı üst başlık çubuğu.
///
/// Solda dairesel Tuğrul karakter amblemi ve `Outfit` başlık,
/// sağda günlük çözülen soru sayacı ve altın/kobalt PRO rozeti yer alır.
class AppTopBar extends ConsumerWidget implements PreferredSizeWidget {
  final String title;

  const AppTopBar({super.key, this.title = 'Sınavist'});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final isCompact = MediaQuery.sizeOf(context).width < 380;
    final hPadding = ResponsiveBreakpoints.horizontalPadding(context);

    final stats = ref.watch(studyStatsProvider);
    final prefs = ref.watch(userPreferencesProvider);
    final dailyLimit = prefs.effectiveDailyFreeLimit();
    final dailySolved = stats.effectiveDailySolvedCount();
    final remainingQuota = (dailyLimit - dailySolved).clamp(0, dailyLimit);
    final isQuotaEmpty = !prefs.isPro && remainingQuota == 0;

    return AppBar(
      centerTitle: false,
      automaticallyImplyLeading: false,
      titleSpacing: hPadding,
      backgroundColor: colorScheme.surface,
      surfaceTintColor: colorScheme.surface.withAlpha(0),
      scrolledUnderElevation: 0,
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(1.5),
        child: Container(height: 1.5, color: colorScheme.outlineVariant),
      ),
      title: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          TourAnchor(
            id: TourAnchorIds.topBarTugrul,
            child: TugrulAvatar(
              mood: TugrulMood.coach,
              size: isCompact ? 32 : 36,
              ringWidth: 2,
              hasShadow: false,
              tooltip: 'Çalışma İpuçları',
              onTap: () =>
                  TugrulTipsSheet.show(context, mood: TugrulMood.coach),
            ),
          ),
          SizedBox(width: isCompact ? 8 : 10),
          Flexible(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style:
                  (isCompact ? textTheme.titleLarge : textTheme.headlineSmall)
                      ?.copyWith(color: colorScheme.onSurface),
            ),
          ),
        ],
      ),
      actions: [
        // Kalan soru çözme hakkı sayacı (PRO: ∞, Ücretsiz: kalan soru adedi)
        Tooltip(
          message: prefs.isPro
              ? 'Sınırsız soru çözme hakkı (PRO)'
              : 'Kalan soru çözme hakkınız: $remainingQuota / $dailyLimit',
          child: Semantics(
            button: !prefs.isPro,
            label: prefs.isPro
                ? 'Sınırsız soru çözme hakkı'
                : 'Kalan soru çözme hakkı $remainingQuota soru',
            child: InkWell(
              key: const ValueKey('top_bar_quota_badge'),
              onTap: prefs.isPro
                  ? null
                  : () {
                      Navigator.of(context, rootNavigator: true).push(
                        MaterialPageRoute(
                          builder: (_) =>
                              PaywallScreen(isQuotaGate: isQuotaEmpty),
                        ),
                      );
                    },
              borderRadius: BorderRadius.circular(10),
              child: Container(
                padding: EdgeInsets.symmetric(
                  horizontal: isCompact ? 8 : 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: isQuotaEmpty
                      ? colorScheme.errorContainer
                      : colorScheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: isQuotaEmpty
                        ? colorScheme.error.withAlpha(130)
                        : colorScheme.secondary.withAlpha(110),
                    width: 1.2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: isQuotaEmpty
                          ? colorScheme.error.withAlpha(55)
                          : colorScheme.secondary.withAlpha(55),
                      offset: const Offset(0, 2),
                      blurRadius: 0,
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    PhosphorIcon(
                      PhosphorIconsFill.lightning,
                      size: 14,
                      color: isQuotaEmpty
                          ? colorScheme.error
                          : colorScheme.secondary,
                    ),
                    if (!prefs.isPro) ...[
                      const SizedBox(width: 4),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 350),
                        transitionBuilder: (child, animation) =>
                            ScaleTransition(
                              scale: CurvedAnimation(
                                parent: animation,
                                curve: Curves.easeOutBack,
                              ),
                              child: FadeTransition(
                                opacity: animation,
                                child: child,
                              ),
                            ),
                        child: Text(
                          '$remainingQuota',
                          key: ValueKey<int>(remainingQuota),
                          style: textTheme.labelMedium?.copyWith(
                            color: isQuotaEmpty
                                ? colorScheme.onErrorContainer
                                : colorScheme.onSecondaryContainer,
                            fontWeight: FontWeight.w700,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ] else ...[
                      const SizedBox(width: 4),
                      Text(
                        '∞',
                        style: textTheme.labelMedium?.copyWith(
                          color: colorScheme.onSecondaryContainer,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
        SizedBox(width: isCompact ? 6 : 8),
        // PRO butonu (PaywallScreen açar)
        Padding(
          padding: EdgeInsets.only(right: hPadding),
          child: Semantics(
            button: true,
            label: prefs.isPro
                ? 'Sınavist PRO Üyeliği Aktif'
                : "Sınavist PRO'ya Geç",
            child: Tooltip(
              message: prefs.isPro
                  ? 'Sınavist PRO Aktif'
                  : "Sınavist PRO'ya Geç",
              child: InkWell(
                onTap: () {
                  Navigator.of(context, rootNavigator: true).push(
                    MaterialPageRoute(builder: (_) => const PaywallScreen()),
                  );
                },
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: isCompact ? 8 : 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: prefs.isPro
                        ? colorScheme.tertiaryContainer
                        : colorScheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: prefs.isPro
                          ? colorScheme.tertiary
                          : colorScheme.tertiary.withAlpha(140),
                      width: 1.2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: colorScheme.tertiary.withAlpha(65),
                        offset: const Offset(0, 2),
                        blurRadius: 0,
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      PhosphorIcon(
                        PhosphorIconsFill.crown,
                        size: 13,
                        color: colorScheme.tertiary,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'PRO',
                        style: textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: prefs.isPro
                              ? colorScheme.onTertiaryContainer
                              : colorScheme.onSurface,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight + 1.5);
}
