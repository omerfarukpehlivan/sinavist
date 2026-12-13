import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:sinavist/core/theme/app_spacing.dart';
import 'package:sinavist/core/utils/responsive_layout.dart';
import 'package:sinavist/features/stats/data/stats_analytics_calculator.dart';
import 'package:sinavist/shared/widgets/kadro_badge.dart';
import 'package:sinavist/shared/widgets/tactile_card.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

/// Mobil-öncelikli 2×2 Analitik KPI Izgarası:
/// 1) Toplam XP & Lig ilerlemesi
/// 2) Ortalama Net + Eğilim & Mini Sparkline (`CustomPainter`)
/// 3) Genel Doğruluk & 3 Parçalı D/Y/B Çubuğu
/// 4) Sınav Hızı (sn/soru, KPSS 65 sn hedefi) & Seri
class StatsKpiGrid extends StatelessWidget {
  final StatsAnalyticsSnapshot analytics;

  const StatsKpiGrid({super.key, required this.analytics});

  @override
  Widget build(BuildContext context) {
    if (ResponsiveBreakpoints.isWideTablet(context)) {
      return IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: _XpLeagueKpiCard(analytics: analytics)),
            AppSpacing.gapHorizontalSm,
            Expanded(child: _AvgNetKpiCard(analytics: analytics)),
            AppSpacing.gapHorizontalSm,
            Expanded(child: _AccuracyKpiCard(analytics: analytics)),
            AppSpacing.gapHorizontalSm,
            Expanded(child: _PaceStreakKpiCard(analytics: analytics)),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: _XpLeagueKpiCard(analytics: analytics)),
              AppSpacing.gapHorizontalSm,
              Expanded(child: _AvgNetKpiCard(analytics: analytics)),
            ],
          ),
        ),
        AppSpacing.gapSm,
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: _AccuracyKpiCard(analytics: analytics)),
              AppSpacing.gapHorizontalSm,
              Expanded(child: _PaceStreakKpiCard(analytics: analytics)),
            ],
          ),
        ),
      ],
    );
  }
}

class _XpLeagueKpiCard extends StatelessWidget {
  final StatsAnalyticsSnapshot analytics;

  const _XpLeagueKpiCard({required this.analytics});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final progress = analytics.leagueProgress;

    return TactileCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              PhosphorIcon(
                PhosphorIconsFill.trophy,
                size: 16,
                color: colorScheme.tertiary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  progress.current.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.labelMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              '${analytics.totalXp} XP',
              style: textTheme.titleLarge?.copyWith(
                color: colorScheme.onSurface,
                fontWeight: FontWeight.w800,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: progress.fraction,
              minHeight: 6,
              backgroundColor: colorScheme.surfaceContainerHighest,
              valueColor: AlwaysStoppedAnimation<Color>(colorScheme.primary),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            progress.next == null
                ? 'Zirve ligdesin'
                : '${progress.xpToNext} XP → ${progress.next!.name}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.labelSmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _AvgNetKpiCard extends StatelessWidget {
  final StatsAnalyticsSnapshot analytics;

  const _AvgNetKpiCard({required this.analytics});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final avgNet = analytics.avgNet;
    final delta = analytics.netDelta;

    return TactileCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              PhosphorIcon(
                PhosphorIconsRegular.chartLineUp,
                size: 16,
                color: colorScheme.primary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Ortalama Net',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.labelMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    avgNet == null ? '–' : avgNet.toStringAsFixed(2),
                    style: textTheme.titleLarge?.copyWith(
                      color: colorScheme.onSurface,
                      fontWeight: FontWeight.w800,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
              if (analytics.sparklineNets.length >= 2) ...[
                const SizedBox(width: 6),
                RepaintBoundary(
                  child: CustomPaint(
                    size: const Size(52, 22),
                    painter: _MiniNetSparklinePainter(
                      values: analytics.sparklineNets,
                      strokeColor: colorScheme.primary,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          if (delta != null)
            Text(
              delta >= 0
                  ? '▲ +${delta.toStringAsFixed(2)} eğilim'
                  : '▼ ${delta.toStringAsFixed(2)} eğilim',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.labelSmall?.copyWith(
                color: delta >= 0 ? colorScheme.secondary : colorScheme.error,
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            )
          else
            Text(
              analytics.totalSolved == 0
                  ? 'Henüz veri yok'
                  : '${analytics.totalSolved} çözülen soru',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.labelSmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }
}

class _AccuracyKpiCard extends StatelessWidget {
  final StatsAnalyticsSnapshot analytics;

  const _AccuracyKpiCard({required this.analytics});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final totalAll =
        analytics.totalCorrect + analytics.totalWrong + analytics.totalEmpty;

    return TactileCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              PhosphorIcon(
                PhosphorIconsRegular.target,
                size: 16,
                color: colorScheme.secondary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Doğru oranı',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.labelMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    analytics.totalSolved == 0
                        ? '–'
                        : '%${analytics.accuracyPercent}',
                    style: textTheme.titleLarge?.copyWith(
                      color: colorScheme.onSurface,
                      fontWeight: FontWeight.w800,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '${analytics.totalSolved}',
                style: textTheme.labelSmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: SizedBox(
              height: 6,
              child: totalAll == 0
                  ? ColoredBox(color: colorScheme.surfaceContainerHighest)
                  : Row(
                      children: [
                        if (analytics.totalCorrect > 0)
                          Expanded(
                            flex: analytics.totalCorrect,
                            child: ColoredBox(color: colorScheme.secondary),
                          ),
                        if (analytics.totalWrong > 0)
                          Expanded(
                            flex: analytics.totalWrong,
                            child: ColoredBox(color: colorScheme.error),
                          ),
                        if (analytics.totalEmpty > 0)
                          Expanded(
                            flex: analytics.totalEmpty,
                            child: ColoredBox(
                              color: colorScheme.outlineVariant,
                            ),
                          ),
                      ],
                    ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '${analytics.totalCorrect}D · ${analytics.totalWrong}Y · ${analytics.totalEmpty}B',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.labelSmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _PaceStreakKpiCard extends StatelessWidget {
  final StatsAnalyticsSnapshot analytics;

  const _PaceStreakKpiCard({required this.analytics});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final sec = analytics.avgSecondsPerQuestion;

    return TactileCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              PhosphorIcon(
                PhosphorIconsRegular.gauge,
                size: 16,
                color: colorScheme.primary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Sınav Hızı',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.labelMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              sec == null ? '–' : '$sec sn/soru',
              style: textTheme.titleLarge?.copyWith(
                color: colorScheme.onSurface,
                fontWeight: FontWeight.w800,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            sec == null
                ? 'Hedef ≤ $kpssTargetSecondsPerQuestion sn'
                : (analytics.isOnExamPace
                      ? 'Sınav temposunda'
                      : 'Hızlanmalısınız'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.labelSmall?.copyWith(
              color: sec == null
                  ? colorScheme.onSurfaceVariant
                  : (analytics.isOnExamPace
                        ? colorScheme.secondary
                        : colorScheme.tertiary),
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: KadroBadge(
              label: '${analytics.streakDays} Gün Seri',
              icon: PhosphorIconsFill.fire,
              tone: KadroBadgeTone.tertiary,
            ),
          ),
        ],
      ),
    );
  }
}

/// Son 10 oturumun net gidişatını hafifçe çizen `CustomPainter` sparkline.
class _MiniNetSparklinePainter extends CustomPainter {
  final List<double> values;
  final Color strokeColor;

  const _MiniNetSparklinePainter({
    required this.values,
    required this.strokeColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;
    final minVal = values.reduce(math.min);
    final maxVal = values.reduce(math.max);
    final span = (maxVal - minVal).abs() < 0.001 ? 1.0 : (maxVal - minVal);

    const pad = 2.0;
    final paint = Paint()
      ..color = strokeColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final path = Path();
    for (var i = 0; i < values.length; i++) {
      final x = pad + (i / (values.length - 1)) * (size.width - pad * 2);
      final normalized = (values[i] - minVal) / span;
      final y = size.height - pad - normalized * (size.height - pad * 2);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _MiniNetSparklinePainter oldDelegate) =>
      oldDelegate.strokeColor != strokeColor || oldDelegate.values != values;
}
