import 'package:flutter/material.dart';
import 'package:sinavist/features/stats/data/stats_analytics_calculator.dart';
import 'package:sinavist/shared/widgets/kadro_badge.dart';
import 'package:sinavist/shared/widgets/tactile_card.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

/// Son 12 haftalık (84 gün) çalışma istikrarı ısı haritası (saf Flutter + `CustomPainter`).
///
/// Yatay kaydırılabilir, açılışta en güncel haftaya hizalanır; herhangi bir güne
/// dokununca altta `"3 Ara · 42 soru (2 oturum)"` özet satırını gösterir.
class StudyActivityHeatmapCard extends StatefulWidget {
  final StudyHeatmapData data;
  final int streakDays;

  const StudyActivityHeatmapCard({
    super.key,
    required this.data,
    required this.streakDays,
  });

  @override
  State<StudyActivityHeatmapCard> createState() =>
      _StudyActivityHeatmapCardState();
}

class _StudyActivityHeatmapCardState extends State<StudyActivityHeatmapCard> {
  static const double _cellSize = 14.0;
  static const double _cellGap = 4.0;
  static const double _monthRowHeight = 16.0;
  static const List<String> _weekdayLabels = [
    'Pzt',
    '',
    'Çar',
    '',
    'Cum',
    '',
    'Paz',
  ];

  final ScrollController _scrollController = ScrollController();
  StudyHeatmapCell? _selectedCell;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _handleTap(TapUpDetails details) {
    final dx = details.localPosition.dx;
    final dy = details.localPosition.dy - _monthRowHeight;
    if (dx < 0 || dy < 0) return;

    const pitch = _cellSize + _cellGap;
    final colIdx = dx ~/ pitch;
    final rowIdx = dy ~/ pitch;
    if (colIdx < 0 ||
        colIdx >= widget.data.columns.length ||
        rowIdx < 0 ||
        rowIdx >= 7) {
      return;
    }

    final cell = widget.data.columns[colIdx][rowIdx];
    if (cell == null) return;
    setState(() => _selectedCell = cell);
  }

  List<Color> _levelColors(ColorScheme colorScheme) => [
    colorScheme.surfaceContainerHighest.withValues(alpha: 0.75),
    colorScheme.secondary.withValues(alpha: 0.25),
    colorScheme.secondary.withValues(alpha: 0.50),
    colorScheme.secondary.withValues(alpha: 0.75),
    colorScheme.secondary,
  ];

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final colors = _levelColors(colorScheme);
    final colsCount = widget.data.columns.length;
    const pitch = _cellSize + _cellGap;
    final gridWidth = colsCount * pitch;
    final gridHeight = _monthRowHeight + 7 * pitch;

    final selected = _selectedCell;
    final detailText = selected == null
        ? 'Detay görmek için bir güne dokunun'
        : (selected.questions > 0
              ? '${selected.label} · ${selected.questions} soru (${selected.sessions} oturum)'
              : '${selected.label} · Çalışma kaydı yok');

    return TactileCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              PhosphorIcon(
                PhosphorIconsRegular.calendarDots,
                size: 18,
                color: colorScheme.secondary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Çalışma İstikrarı', style: textTheme.titleMedium),
                    Text(
                      '${widget.data.activeDays} aktif gün · ${widget.data.totalQuestions} soru',
                      style: textTheme.labelSmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 110),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: KadroBadge(
                    label: '${widget.streakDays} gün seri',
                    icon: PhosphorIconsFill.fire,
                    tone: KadroBadgeTone.tertiary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: _monthRowHeight, right: 6),
                child: Column(
                  children: [
                    for (var r = 0; r < 7; r++)
                      SizedBox(
                        height: pitch,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            _weekdayLabels[r],
                            style: textTheme.labelSmall?.copyWith(
                              fontSize: 10,
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  controller: _scrollController,
                  scrollDirection: Axis.horizontal,
                  child: GestureDetector(
                    onTapUp: _handleTap,
                    child: RepaintBoundary(
                      child: CustomPaint(
                        size: Size(gridWidth, gridHeight),
                        painter: _HeatmapGridPainter(
                          data: widget.data,
                          levelColors: colors,
                          borderColor: colorScheme.outlineVariant.withValues(
                            alpha: 0.45,
                          ),
                          todayBorderColor: colorScheme.primary,
                          selectedIso: _selectedCell?.isoDate,
                          monthStyle:
                              (textTheme.labelSmall ?? const TextStyle())
                                  .copyWith(
                                    fontSize: 10,
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  detailText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.labelSmall?.copyWith(
                    color: selected != null
                        ? colorScheme.onSurface
                        : colorScheme.onSurfaceVariant,
                    fontWeight: selected != null
                        ? FontWeight.w600
                        : FontWeight.w400,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Az',
                    style: textTheme.labelSmall?.copyWith(
                      fontSize: 10,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: 4),
                  for (final c in colors)
                    Container(
                      width: 10,
                      height: 10,
                      margin: const EdgeInsets.symmetric(horizontal: 1.5),
                      decoration: BoxDecoration(
                        color: c,
                        borderRadius: BorderRadius.circular(2.5),
                      ),
                    ),
                  const SizedBox(width: 4),
                  Text(
                    'Çok',
                    style: textTheme.labelSmall?.copyWith(
                      fontSize: 10,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeatmapGridPainter extends CustomPainter {
  static const double _cellSize = 14.0;
  static const double _cellGap = 4.0;
  static const double _monthRowHeight = 16.0;

  final StudyHeatmapData data;
  final List<Color> levelColors;
  final Color borderColor;
  final Color todayBorderColor;
  final String? selectedIso;
  final TextStyle monthStyle;

  const _HeatmapGridPainter({
    required this.data,
    required this.levelColors,
    required this.borderColor,
    required this.todayBorderColor,
    required this.selectedIso,
    required this.monthStyle,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const pitch = _cellSize + _cellGap;

    for (final header in data.monthHeaders) {
      final tp = TextPainter(
        text: TextSpan(text: header.label, style: monthStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(header.colIndex * pitch, 0));
    }

    final fillPaint = Paint()..style = PaintingStyle.fill;
    final strokePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    for (var colIdx = 0; colIdx < data.columns.length; colIdx++) {
      final col = data.columns[colIdx];
      for (var rowIdx = 0; rowIdx < col.length; rowIdx++) {
        final cell = col[rowIdx];
        if (cell == null) continue;

        final rect = RRect.fromRectAndRadius(
          Rect.fromLTWH(
            colIdx * pitch,
            _monthRowHeight + rowIdx * pitch,
            _cellSize,
            _cellSize,
          ),
          const Radius.circular(3.5),
        );

        fillPaint.color = levelColors[cell.level.clamp(0, 4)];
        canvas.drawRRect(rect, fillPaint);

        final isSelected = selectedIso == cell.isoDate;
        strokePaint
          ..color = (isSelected || cell.isToday)
              ? todayBorderColor
              : borderColor
          ..strokeWidth = isSelected ? 1.8 : (cell.isToday ? 1.4 : 0.8);
        canvas.drawRRect(rect, strokePaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _HeatmapGridPainter oldDelegate) =>
      oldDelegate.data != data ||
      oldDelegate.selectedIso != selectedIso ||
      oldDelegate.todayBorderColor != todayBorderColor;
}
