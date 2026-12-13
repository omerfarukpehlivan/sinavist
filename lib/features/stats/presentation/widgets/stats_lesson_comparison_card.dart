import 'package:flutter/material.dart';
import 'package:sinavist/features/stats/data/stats_analytics_calculator.dart';
import 'package:sinavist/shared/widgets/tactile_card.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

/// Ders Bazlı Karşılaştırma Kartı (`Ustalık %` | `D / Y / B` geçişli).
///
/// Mobilde yatay eksende sıkışmayı önlemek için 6 KPSS dersini dikey satırlarda,
/// her satırda okunaklı yatay ilerleme veya yığılı D/Y/B çubuğu ile gösterir.
/// Renk bantları web ile aynı: `≥%75` yeşil, `≥%50` primary, `<%50` kehribar.
class StatsLessonComparisonCard extends StatefulWidget {
  final List<LessonComparisonRow> rows;

  const StatsLessonComparisonCard({super.key, required this.rows});

  @override
  State<StatsLessonComparisonCard> createState() =>
      _StatsLessonComparisonCardState();
}

class _StatsLessonComparisonCardState extends State<StatsLessonComparisonCard> {
  LessonCompareMode _mode = LessonCompareMode.mastery;

  Color _masteryColor(int percent, ColorScheme colorScheme) {
    if (percent >= 75) return colorScheme.secondary;
    if (percent >= 50) return colorScheme.primary;
    return colorScheme.tertiary;
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return TactileCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              PhosphorIcon(
                PhosphorIconsRegular.chartBarHorizontal,
                size: 18,
                color: colorScheme.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Ders Bazlı Karşılaştırma',
                  style: textTheme.titleMedium,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          FittedBox(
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
                children: [
                  _modeButton(
                    context,
                    key: const ValueKey('stats_lesson_mode_mastery'),
                    label: 'Ustalık %',
                    selected: _mode == LessonCompareMode.mastery,
                    onTap: () =>
                        setState(() => _mode = LessonCompareMode.mastery),
                  ),
                  _modeButton(
                    context,
                    key: const ValueKey('stats_lesson_mode_breakdown'),
                    label: 'D / Y / B',
                    selected: _mode == LessonCompareMode.breakdown,
                    onTap: () =>
                        setState(() => _mode = LessonCompareMode.breakdown),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < widget.rows.length; i++) ...[
            if (i > 0) const SizedBox(height: 6),
            _buildLessonRow(context, widget.rows[i]),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 12,
            runSpacing: 4,
            children: _mode == LessonCompareMode.mastery
                ? [
                    _legendDot(context, colorScheme.secondary, '≥%75 Güçlü'),
                    _legendDot(context, colorScheme.primary, '%50–74 Orta'),
                    _legendDot(context, colorScheme.tertiary, '<%50 Geliştir'),
                  ]
                : [
                    _legendDot(context, colorScheme.secondary, 'Doğru'),
                    _legendDot(context, colorScheme.error, 'Yanlış'),
                    _legendDot(context, colorScheme.outlineVariant, 'Boş'),
                  ],
          ),
        ],
      ),
    );
  }

  Widget _modeButton(
    BuildContext context, {
    required Key key,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Material(
      color: selected ? colorScheme.primary : Colors.transparent,
      borderRadius: BorderRadius.circular(7),
      child: InkWell(
        key: key,
        borderRadius: BorderRadius.circular(7),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          child: Text(
            label,
            style: textTheme.labelSmall?.copyWith(
              color: selected
                  ? colorScheme.onPrimary
                  : colorScheme.onSurfaceVariant,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLessonRow(BuildContext context, LessonComparisonRow row) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final hasData = row.solved > 0 || row.totalWithEmpty > 0;
    final barColor = _masteryColor(row.accuracyPercent, colorScheme);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                row.shortLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: colorScheme.onSurface,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              !hasData
                  ? 'Henüz yok'
                  : (_mode == LessonCompareMode.mastery
                        ? '%${row.accuracyPercent} · ${row.solved} soru'
                        : '${row.correct}D · ${row.wrong}Y · ${row.empty}B'),
              style: textTheme.labelSmall?.copyWith(
                color: hasData
                    ? colorScheme.onSurface
                    : colorScheme.onSurfaceVariant,
                fontWeight: hasData ? FontWeight.w700 : FontWeight.w500,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: 5),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: SizedBox(
            height: 8,
            child: !hasData
                ? ColoredBox(color: colorScheme.surfaceContainerHighest)
                : (_mode == LessonCompareMode.mastery
                      ? LinearProgressIndicator(
                          value: (row.accuracyPercent / 100.0).clamp(0.0, 1.0),
                          minHeight: 8,
                          backgroundColor: colorScheme.surfaceContainerHighest,
                          valueColor: AlwaysStoppedAnimation<Color>(barColor),
                        )
                      : Row(
                          children: [
                            if (row.correct > 0)
                              Expanded(
                                flex: row.correct,
                                child: ColoredBox(color: colorScheme.secondary),
                              ),
                            if (row.wrong > 0)
                              Expanded(
                                flex: row.wrong,
                                child: ColoredBox(color: colorScheme.error),
                              ),
                            if (row.empty > 0)
                              Expanded(
                                flex: row.empty,
                                child: ColoredBox(
                                  color: colorScheme.outlineVariant,
                                ),
                              ),
                          ],
                        )),
          ),
        ),
      ],
    );
  }

  Widget _legendDot(BuildContext context, Color color, String label) {
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: textTheme.labelSmall?.copyWith(
            color: colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
