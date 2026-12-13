import 'package:flutter/material.dart';
import 'package:sinavist/features/stats/data/league_tiers.dart';
import 'package:sinavist/features/stats/data/stats_analytics_calculator.dart';
import 'package:sinavist/shared/widgets/tactile_card.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:sinavist/features/tour/presentation/tour_anchor.dart';

/// Görsel Lig Yolu (4 kademe: Bronz → Gümüş → Altın → Müsteşar).
///
/// Açılan kademelerde onay tiki, aktif kademede primary vurgu, altta ilerleme
/// çubuğu ve `"~X test kaldı"` öngörüsü gösterir.
class LeagueJourneyCard extends StatelessWidget {
  final StatsAnalyticsSnapshot analytics;

  const LeagueJourneyCard({super.key, required this.analytics});

  String _shortTierName(LeagueTier tier) {
    if (tier == LeagueTiers.bronze) return 'Bronz';
    if (tier == LeagueTiers.silver) return 'Gümüş';
    if (tier == LeagueTiers.gold) return 'Altın';
    return 'Müsteşar';
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final progress = analytics.leagueProgress;

    return TourAnchor(
      id: TourAnchorIds.statsLeague,
      child: TactileCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                PhosphorIcon(
                  PhosphorIconsFill.trophy,
                  size: 18,
                  color: colorScheme.tertiary,
                ),
                const SizedBox(width: 8),
                Expanded(child: Text('Lig Yolu', style: textTheme.titleMedium)),
                Text(
                  '${analytics.totalXp} XP',
                  style: textTheme.labelMedium?.copyWith(
                    color: colorScheme.primary,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                for (var i = 0; i < LeagueTiers.all.length; i++) ...[
                  if (i > 0) const SizedBox(width: 6),
                  Expanded(
                    child: _TierStepTile(
                      label: _shortTierName(LeagueTiers.all[i]),
                      minXp: LeagueTiers.all[i].minXp,
                      isUnlocked: LeagueTiers.hasReached(
                        analytics.totalXp,
                        LeagueTiers.all[i],
                      ),
                      isCurrent:
                          LeagueTiers.all[i].name == progress.current.name,
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: progress.fraction,
                minHeight: 7,
                backgroundColor: colorScheme.surfaceContainerHighest,
                valueColor: AlwaysStoppedAnimation<Color>(colorScheme.primary),
              ),
            ),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    progress.next == null
                        ? 'Tüm lig basamaklarını tamamladınız!'
                        : '${progress.next!.name} için ${progress.xpToNext} XP kaldı',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.labelSmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                if (progress.next != null) ...[
                  const SizedBox(width: 8),
                  Text(
                    '~${analytics.estimatedTestsToNextTier} test kaldı',
                    style: textTheme.labelSmall?.copyWith(
                      color: colorScheme.primary,
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _TierStepTile extends StatelessWidget {
  final String label;
  final int minXp;
  final bool isUnlocked;
  final bool isCurrent;

  const _TierStepTile({
    required this.label,
    required this.minXp,
    required this.isUnlocked,
    required this.isCurrent,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    final bg = isCurrent
        ? colorScheme.primaryContainer.withValues(alpha: 0.7)
        : (isUnlocked
              ? colorScheme.secondaryContainer.withValues(alpha: 0.45)
              : colorScheme.surfaceContainerLow);
    final border = isCurrent
        ? colorScheme.primary
        : (isUnlocked
              ? colorScheme.secondary.withValues(alpha: 0.5)
              : colorScheme.outlineVariant);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: border, width: isCurrent ? 1.6 : 1.0),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          PhosphorIcon(
            isCurrent
                ? PhosphorIconsFill.crown
                : (isUnlocked
                      ? PhosphorIconsFill.checkCircle
                      : PhosphorIconsRegular.lockSimple),
            size: 16,
            color: isCurrent
                ? colorScheme.primary
                : (isUnlocked
                      ? colorScheme.secondary
                      : colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: textTheme.labelSmall?.copyWith(
              fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w600,
              color: isCurrent ? colorScheme.primary : colorScheme.onSurface,
            ),
          ),
          Text(
            '$minXp',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.labelSmall?.copyWith(
              fontSize: 10,
              color: colorScheme.onSurfaceVariant,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
