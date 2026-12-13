import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:sinavist/features/stats/data/models/quiz_session_record.dart';
import 'package:sinavist/features/stats/data/stats_analytics_calculator.dart';
import 'package:sinavist/shared/widgets/tactile_card.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

/// Etkileşimli Net & Doğruluk Trend Kartı (`fl_chart` `LineChart`).
///
/// Üstte dokunmatik segmentlerle Metrik (`Net` | `Doğruluk %`) ve
/// Aralık (`7G` | `30G` | `Tümü`) seçimi sunar; ortalama değer için
/// kesikli yatay referans çizgisi ve oturum detay tooltip'i içerir.
class StatsTrendChartCard extends StatefulWidget {
  final List<QuizSessionRecord> sessions;

  const StatsTrendChartCard({super.key, required this.sessions});

  @override
  State<StatsTrendChartCard> createState() => _StatsTrendChartCardState();
}

class _StatsTrendChartCardState extends State<StatsTrendChartCard> {
  StatsTrendMetric _metric = StatsTrendMetric.net;
  StatsTrendRange _range = StatsTrendRange.days30;
  late List<TrendSessionPoint> _points;

  @override
  void initState() {
    super.initState();
    _points = buildTrendPoints(widget.sessions, _range);
  }

  @override
  void didUpdateWidget(covariant StatsTrendChartCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.sessions, widget.sessions)) {
      _points = buildTrendPoints(widget.sessions, _range);
    }
  }

  void _setRange(StatsTrendRange next) {
    if (_range == next) return;
    setState(() {
      _range = next;
      _points = buildTrendPoints(widget.sessions, _range);
    });
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final isNet = _metric == StatsTrendMetric.net;
    final lineColor = isNet ? colorScheme.primary : colorScheme.secondary;

    return TactileCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              PhosphorIcon(
                PhosphorIconsRegular.chartLineUp,
                size: 18,
                color: lineColor,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  isNet ? 'Net Gelişim Trendi' : 'Doğruluk % Trendi',
                  style: textTheme.titleMedium,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _MiniSegmentGroup<StatsTrendMetric>(
                selected: _metric,
                onSelected: (v) => setState(() => _metric = v),
                items: const [
                  (
                    StatsTrendMetric.net,
                    'Net',
                    ValueKey('stats_trend_metric_net'),
                  ),
                  (
                    StatsTrendMetric.accuracy,
                    'Doğruluk %',
                    ValueKey('stats_trend_metric_accuracy'),
                  ),
                ],
              ),
              _MiniSegmentGroup<StatsTrendRange>(
                selected: _range,
                onSelected: _setRange,
                items: const [
                  (
                    StatsTrendRange.days7,
                    '7G',
                    ValueKey('stats_trend_range_7d'),
                  ),
                  (
                    StatsTrendRange.days30,
                    '30G',
                    ValueKey('stats_trend_range_30d'),
                  ),
                  (
                    StatsTrendRange.all,
                    'Tümü',
                    ValueKey('stats_trend_range_all'),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (_points.isEmpty)
            _buildEmptyState(context)
          else
            _buildChart(context, lineColor, isNet),
        ],
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final hasAnySession = widget.sessions.isNotEmpty;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Column(
        children: [
          PhosphorIcon(
            PhosphorIconsRegular.chartLine,
            size: 24,
            color: colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 8),
          Text(
            hasAnySession ? 'Bu aralıkta tamamlanan oturum bulunmuyor.' : 'İlk testinizi çözdüğünüzde net ve doğruluk trendiniz burada çizilecek.',
            textAlign: TextAlign.center,
            style: textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          if (hasAnySession && _range != StatsTrendRange.all) ...[
            const SizedBox(height: 10),
            OutlinedButton(
              key: const ValueKey('stats_trend_show_all_button'),
              onPressed: () => _setRange(StatsTrendRange.all),
              child: const Text('Tümünü Göster'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildChart(BuildContext context, Color lineColor, bool isNet) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    final values = _points
        .map((p) => isNet ? p.net : p.accuracyPercent.toDouble())
        .toList(growable: false);
    final avgValue = values.reduce((a, b) => a + b) / values.length;

    double minY;
    double maxY;
    if (isNet) {
      final rawMin = values.reduce(math.min);
      final rawMax = values.reduce(math.max);
      minY = math.min(0.0, (rawMin - 1).floorToDouble());
      maxY = math.max(5.0, (rawMax + 2).ceilToDouble());
    } else {
      minY = 0;
      maxY = 100;
    }

    final yInterval = isNet
        ? math.max(1.0, ((maxY - minY) / 4).ceilToDouble())
        : 25.0;

    final spots = [
      for (var i = 0; i < _points.length; i++) FlSpot(i.toDouble(), values[i]),
    ];

    final xStep = math.max(1, (_points.length / 4).ceil());

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 170,
          child: RepaintBoundary(
            child: LineChart(
              LineChartData(
                minX: 0,
                maxX: math.max(1, _points.length - 1).toDouble(),
                minY: minY,
                maxY: maxY,
                clipData: const FlClipData.all(),
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  horizontalInterval: yInterval,
                  getDrawingHorizontalLine: (_) => FlLine(
                    color: colorScheme.outlineVariant.withValues(alpha: 0.6),
                    strokeWidth: 0.8,
                  ),
                ),
                borderData: FlBorderData(show: false),
                extraLinesData: ExtraLinesData(
                  horizontalLines: [
                    HorizontalLine(
                      y: avgValue,
                      color: lineColor.withValues(alpha: 0.7),
                      strokeWidth: 1.4,
                      dashArray: const [5, 4],
                      label: HorizontalLineLabel(
                        show: true,
                        alignment: Alignment.topRight,
                        padding: const EdgeInsets.only(right: 4, bottom: 2),
                        style: (textTheme.labelSmall ?? const TextStyle())
                            .copyWith(
                              color: lineColor,
                              fontWeight: FontWeight.w700,
                              fontSize: 10,
                            ),
                        labelResolver: (_) => isNet
                            ? 'Ort. ${avgValue.toStringAsFixed(1)}'
                            : 'Ort. %${avgValue.round()}',
                      ),
                    ),
                  ],
                ),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  rightTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 34,
                      interval: yInterval,
                      getTitlesWidget: (value, meta) => Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: Text(
                          isNet
                              ? value.toStringAsFixed(0)
                              : '${value.toInt()}%',
                          style: textTheme.labelSmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                            fontSize: 10,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 26,
                      interval: 1,
                      getTitlesWidget: (value, meta) {
                        final idx = value.toInt();
                        if (idx < 0 || idx >= _points.length) {
                          return const SizedBox.shrink();
                        }
                        if (idx != 0 &&
                            idx != _points.length - 1 &&
                            idx % xStep != 0) {
                          return const SizedBox.shrink();
                        }
                        return Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            _points[idx].dateLabel,
                            style: textTheme.labelSmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                              fontSize: 10,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                lineTouchData: LineTouchData(
                  enabled: true,
                  handleBuiltInTouches: true,
                  touchTooltipData: LineTouchTooltipData(
                    getTooltipColor: (_) => colorScheme.onSurface,
                    tooltipBorderRadius: BorderRadius.circular(10),
                    fitInsideHorizontally: true,
                    fitInsideVertically: true,
                    getTooltipItems: (touchedSpots) {
                      return touchedSpots.map((spot) {
                        final idx = spot.x.toInt().clamp(0, _points.length - 1);
                        final p = _points[idx];
                        return LineTooltipItem(
                          '${p.title}\n${p.dateLabel} · Net ${p.net.toStringAsFixed(2)} · %${p.accuracyPercent}\n${p.correct}D · ${p.wrong}Y · ${p.empty}B',
                          (textTheme.labelSmall ?? const TextStyle()).copyWith(
                            color: colorScheme.surface,
                            fontWeight: FontWeight.w600,
                            height: 1.35,
                          ),
                        );
                      }).toList();
                    },
                  ),
                ),
                lineBarsData: [
                  LineChartBarData(
                    spots: spots,
                    isCurved: _points.length > 2,
                    preventCurveOverShooting: true,
                    color: lineColor,
                    barWidth: 2.6,
                    isStrokeCapRound: true,
                    dotData: FlDotData(
                      show: _points.length <= 15,
                      getDotPainter: (spot, percent, bar, index) =>
                          FlDotCirclePainter(
                            radius: 3.4,
                            color: colorScheme.surface,
                            strokeWidth: 2.2,
                            strokeColor: lineColor,
                          ),
                    ),
                    belowBarData: BarAreaData(
                      show: true,
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          lineColor.withValues(alpha: 0.24),
                          lineColor.withValues(alpha: 0.02),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _MiniSegmentGroup<T> extends StatelessWidget {
  final T selected;
  final ValueChanged<T> onSelected;
  final List<(T, String, Key)> items;

  const _MiniSegmentGroup({
    required this.selected,
    required this.onSelected,
    required this.items,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: colorScheme.outlineVariant),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: items.map((entry) {
            final isSelected = entry.$1 == selected;
            return Material(
              color: isSelected ? colorScheme.primary : Colors.transparent,
              borderRadius: BorderRadius.circular(7),
              child: InkWell(
                key: entry.$3,
                borderRadius: BorderRadius.circular(7),
                onTap: () => onSelected(entry.$1),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 5,
                  ),
                  child: Text(
                    entry.$2,
                    style: textTheme.labelSmall?.copyWith(
                      color: isSelected
                          ? colorScheme.onPrimary
                          : colorScheme.onSurfaceVariant,
                      fontWeight: isSelected
                          ? FontWeight.w700
                          : FontWeight.w600,
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }
}
