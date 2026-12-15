import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:sinavist/features/tour/presentation/tour_anchor.dart';
import 'package:sinavist/features/tour/presentation/tour_models.dart';
import 'package:sinavist/shared/widgets/tactile_card.dart';
import 'package:sinavist/shared/widgets/tugrul_avatar.dart';

/// Ekranı karartıp tek bir öğeyi aydınlatan, yanında Tuğrul'un konuşma
/// balonunu gösteren tanıtım turu katmanı.
///
/// Şeffaf bir rota olarak açılır: Android geri tuşu turu atlar ve başka bir
/// pencere (rozet kutlaması vb.) açıkken altta kalan ekranın rotası "güncel"
/// sayılmadığı için turlar birbirinin üstüne binmez.
///
/// Web/Angular karşılığı: CDK Overlay ile açılan `TourSpotlightComponent`.
abstract final class SpotlightTour {
  /// Turu açar ve nasıl kapandığını döner.
  static Future<TourOutcome> show(
    BuildContext context,
    TourDefinition definition,
  ) async {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final result = await Navigator.of(context, rootNavigator: true)
        .push<TourOutcome>(
          PageRouteBuilder<TourOutcome>(
            opaque: false,
            barrierDismissible: false,
            transitionDuration: reduceMotion
                ? Duration.zero
                : const Duration(milliseconds: 220),
            reverseTransitionDuration: reduceMotion
                ? Duration.zero
                : const Duration(milliseconds: 180),
            pageBuilder: (_, _, _) => SpotlightTourView(definition: definition),
            transitionsBuilder: (_, animation, _, child) =>
                FadeTransition(opacity: animation, child: child),
          ),
        );
    return result ?? TourOutcome.skipped;
  }
}

/// Tur katmanının kendisi (testlerde doğrudan da çizilebilir).
class SpotlightTourView extends StatefulWidget {
  final TourDefinition definition;

  const SpotlightTourView({super.key, required this.definition});

  @override
  State<SpotlightTourView> createState() => _SpotlightTourViewState();
}

class _SpotlightTourViewState extends State<SpotlightTourView> {
  late List<TourStep> _steps;
  int _index = 0;
  Rect? _hole;
  bool _ready = false;
  Size? _lastSize;
  int _measureToken = 0;

  TourStep get _step => _steps[_index];
  bool get _isLast => _index == _steps.length - 1;

  @override
  void initState() {
    super.initState();
    _steps = widget.definition.steps;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // Ekranda olmayan öğelerin adımları baştan çıkarılır (örn. karalama
      // defteri bu soruda kapalıysa). Öğesiz (ortadaki) adımlar kalır.
      final visible = widget.definition.steps
          .where(
            (s) =>
                s.anchorId == null ||
                TourAnchorRegistry.contextFor(s.anchorId!) != null,
          )
          .toList();
      if (visible.isEmpty) {
        Navigator.of(context).pop(TourOutcome.completed);
        return;
      }
      setState(() => _steps = visible);
      unawaited(_prepareStep());
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final size = MediaQuery.sizeOf(context);
    if (_lastSize != null && _lastSize != size && _ready) {
      // Döndürme / bölünmüş ekran: vurgu yeniden ölçülür.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_prepareStep(scroll: false));
      });
    }
    _lastSize = size;
  }

  Future<void> _prepareStep({bool scroll = true}) async {
    final token = ++_measureToken;
    final anchorId = _step.anchorId;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (anchorId == null) {
      setState(() {
        _hole = null;
        _ready = true;
      });
      return;
    }

    setState(() => _ready = false);
    final anchorContext = TourAnchorRegistry.contextFor(anchorId);
    if (scroll && anchorContext != null && anchorContext.mounted) {
      try {
        await Scrollable.ensureVisible(
          anchorContext,
          alignment: 0.3,
          duration: reduceMotion
              ? Duration.zero
              : const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        );
      } catch (_) {
        // Kaydırılabilir alan yoksa sorun değil.
      }
      await WidgetsBinding.instance.endOfFrame;
    }
    if (!mounted || token != _measureToken) return;

    final myBox = context.findRenderObject();
    Rect? hole;
    final global = TourAnchorRegistry.rectFor(anchorId);
    if (global != null && myBox is RenderBox && myBox.hasSize) {
      final local = myBox.globalToLocal(global.topLeft) & global.size;
      final screen = Offset.zero & myBox.size;
      final visible = local.intersect(screen);
      final isVisible =
          visible.width > 8 &&
          visible.height > 8 &&
          visible.width * visible.height >= local.width * local.height * 0.4;
      if (isVisible) hole = local;
    }
    setState(() {
      _hole = hole;
      _ready = true;
    });
  }

  void _next() {
    if (_isLast) {
      Navigator.of(context).pop(TourOutcome.completed);
      return;
    }
    setState(() => _index++);
    unawaited(_prepareStep());
  }

  void _skip() => Navigator.of(context).pop(TourOutcome.skipped);

  void _cta() => Navigator.of(context).pop(TourOutcome.ctaPressed);

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final padding = MediaQuery.paddingOf(context);

    return Material(
      type: MaterialType.transparency,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = constraints.biggest;
          // Ekran kenarındaki öğelerde (örn. sağ üstteki bayrak) vurgu
          // ekran dışına taşmasın.
          final hole = _hole
              ?.inflate(_step.padding)
              .intersect((Offset.zero & size).deflate(3));
          return Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  // Karartılmış alana dokunmak turu kapatmaz; yanlışlıkla
                  // atlamayı önler.
                  onTap: () {},
                  child: TweenAnimationBuilder<Rect?>(
                    // Vurgusuz adımda delik ekranın ortasında sıfır boyuta küçülür.
                    tween: RectTween(
                      end:
                          hole ??
                          Rect.fromCenter(
                            center: size.center(Offset.zero),
                            width: 0,
                            height: 0,
                          ),
                    ),
                    duration: reduceMotion
                        ? Duration.zero
                        : const Duration(milliseconds: 280),
                    curve: Curves.easeOutCubic,
                    builder: (context, rect, _) => CustomPaint(
                      painter: SpotlightPainter(
                        hole: rect,
                        circular: _step.circular,
                        scrimColor: Colors.black.withAlpha(170),
                        borderColor: colorScheme.primaryContainer,
                      ),
                    ),
                  ),
                ),
              ),
              if (_ready)
                _buildPositionedBubble(
                  context,
                  size: size,
                  hole: hole,
                  safe: padding,
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildPositionedBubble(
    BuildContext context, {
    required Size size,
    required Rect? hole,
    required EdgeInsets safe,
  }) {
    return Positioned.fill(
      child: CustomSingleChildLayout(
        delegate: _TourBubbleLayoutDelegate(hole: hole, safe: safe),
        child: _TourBubble(
          key: ValueKey('tour_bubble_$_index'),
          step: _step,
          index: _index,
          total: _steps.length,
          isLast: _isLast,
          ctaLabel: widget.definition.ctaLabel,
          secondaryLabel: widget.definition.secondaryLabel,
          onNext: _next,
          onSkip: _skip,
          onCta: _cta,
        ),
      ),
    );
  }
}

/// Konuşma balonunu güvenli ekran sınırları içinde tutar.
///
/// Önce vurgulanan öğenin altına veya üstüne tam sığıp sığmadığını kontrol
/// eder; öğe çok yüksekse (örn. Ana Sayfa günlük görev kartı) balonun ekran
/// dışına taşmasını engelleyip güvenli kenara hizalar.
class _TourBubbleLayoutDelegate extends SingleChildLayoutDelegate {
  static const double _gap = 14.0;
  static const double _side = 16.0;
  static const double _edgeMargin = 12.0;
  static const double _maxWidth = 420.0;

  final Rect? hole;
  final EdgeInsets safe;

  const _TourBubbleLayoutDelegate({required this.hole, required this.safe});

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final maxWidth = math.min(
      _maxWidth,
      math.max(0.0, constraints.maxWidth - _side * 2),
    );
    final maxHeight = math.max(
      0.0,
      constraints.maxHeight - safe.top - safe.bottom - _edgeMargin * 2,
    );
    return BoxConstraints(maxWidth: maxWidth, maxHeight: maxHeight);
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    const minX = _side;
    final maxX = math.max(minX, size.width - _side - childSize.width);
    final dx = ((size.width - childSize.width) / 2).clamp(minX, maxX);

    final minY = safe.top + _edgeMargin;
    final maxY = math.max(
      minY,
      size.height - safe.bottom - _edgeMargin - childSize.height,
    );

    final rect = hole;
    if (rect == null) {
      final centeredY =
          safe.top + (size.height - safe.top - safe.bottom - childSize.height) / 2;
      return Offset(dx, centeredY.clamp(minY, maxY));
    }

    final belowY = rect.bottom + _gap;
    final aboveY = rect.top - _gap - childSize.height;
    final fitsBelow = belowY <= maxY;
    final fitsAbove = aboveY >= minY;
    final spaceBelow = size.height - rect.bottom - safe.bottom;
    final spaceAbove = rect.top - safe.top;

    final double dy;
    if (fitsBelow && fitsAbove) {
      dy = spaceBelow >= spaceAbove ? belowY : aboveY;
    } else if (fitsBelow) {
      dy = belowY;
    } else if (fitsAbove) {
      dy = aboveY;
    } else {
      // Her iki taraf da balonu tamamen sığdıramıyorsa (ör. çok uzun kart),
      // daha geniş tarafa yaslanarak ekran içinde kal.
      dy = spaceBelow >= spaceAbove ? maxY : minY;
    }

    return Offset(dx, dy.clamp(minY, maxY));
  }

  @override
  bool shouldRelayout(covariant _TourBubbleLayoutDelegate oldDelegate) =>
      oldDelegate.hole != hole || oldDelegate.safe != safe;
}

/// Tuğrul'un konuşma balonu: başlık, açıklama, adım sayacı ve düğmeler.
class _TourBubble extends StatelessWidget {
  final TourStep step;
  final int index;
  final int total;
  final bool isLast;
  final String? ctaLabel;
  final String secondaryLabel;
  final VoidCallback onNext;
  final VoidCallback onSkip;
  final VoidCallback onCta;

  const _TourBubble({
    super.key,
    required this.step,
    required this.index,
    required this.total,
    required this.isLast,
    required this.ctaLabel,
    required this.secondaryLabel,
    required this.onNext,
    required this.onSkip,
    required this.onCta,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final hasCta = isLast && ctaLabel != null;

    return Semantics(
      container: true,
      liveRegion: true,
      label: 'Tanıtım turu, adım ${index + 1} / $total',
      child: TactileCard(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
        borderColor: colorScheme.primary.withAlpha(120),
        lipColor: colorScheme.primary.withAlpha(90),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: SingleChildScrollView(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TugrulAvatar(
                      mood: step.mood,
                      size: 48,
                      ringWidth: 2,
                      hasShadow: false,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            step.title,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: colorScheme.onSurface,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            step.body,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                if (total > 1)
                  _StepDots(index: index, total: total)
                else
                  const SizedBox.shrink(),
                const SizedBox(width: 8),
                // Dar ekranda veya büyük yazı boyutunda düğmeler alt satıra
                // kayar; taşma olmaz.
                Expanded(
                  child: Wrap(
                    alignment: WrapAlignment.end,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 4,
                    runSpacing: 4,
                    children: [
                      if (hasCta)
                        TextButton(
                          key: const ValueKey('tour_secondary_button'),
                          onPressed: onNext,
                          child: Text(secondaryLabel),
                        )
                      else if (!isLast)
                        TextButton(
                          key: const ValueKey('tour_skip_button'),
                          onPressed: onSkip,
                          child: const Text('Atla'),
                        ),
                      FilledButton(
                        key: const ValueKey('tour_next_button'),
                        onPressed: hasCta ? onCta : onNext,
                        child: Text(
                          hasCta ? ctaLabel! : (isLast ? 'Anladım' : 'İleri'),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StepDots extends StatelessWidget {
  final int index;
  final int total;

  const _StepDots({required this.index, required this.total});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return ExcludeSemantics(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < total; i++)
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              margin: const EdgeInsets.only(right: 4),
              width: i == index ? 16 : 6,
              height: 6,
              decoration: BoxDecoration(
                color: i <= index
                    ? colorScheme.primary
                    : colorScheme.outlineVariant,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
        ],
      ),
    );
  }
}

/// Karartma katmanını çizer; [hole] alanını boş bırakıp çevresine ince bir
/// vurgu çizgisi ekler.
class SpotlightPainter extends CustomPainter {
  final Rect? hole;
  final bool circular;
  final Color scrimColor;
  final Color borderColor;

  const SpotlightPainter({
    required this.hole,
    required this.circular,
    required this.scrimColor,
    required this.borderColor,
  });

  RRect _holeShape(Rect rect) => RRect.fromRectAndRadius(
    rect,
    Radius.circular(circular ? rect.shortestSide / 2 : 14),
  );

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size);
    final rect = hole;
    if (rect != null && !rect.isEmpty) path.addRRect(_holeShape(rect));
    canvas.drawPath(path, Paint()..color = scrimColor);
    if (rect != null && !rect.isEmpty) {
      canvas.drawRRect(
        _holeShape(rect),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = borderColor,
      );
    }
  }

  @override
  bool shouldRepaint(covariant SpotlightPainter oldDelegate) =>
      oldDelegate.hole != hole ||
      oldDelegate.circular != circular ||
      oldDelegate.scrimColor != scrimColor ||
      oldDelegate.borderColor != borderColor;
}
