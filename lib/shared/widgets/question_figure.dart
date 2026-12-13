import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:sinavist/core/utils/figure_svg.dart';
import 'package:sinavist/shared/widgets/diagram_card_shell.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

/// Soru veya konu anlatımı şeklini (güvenli SVG) temaya uygun renkte çizer.
///
/// Şekiller renk içermez: çizgi ve yazılar `currentColor` kullanır, burada
/// [SvgTheme] ile temanın `onSurface` rengine bağlanır. Böylece aynı şekil açık
/// ve koyu temada kendiliğinden doğru görünür.
///
/// Performans (`TASK-182`): [SvgStringLoader] örneği `svg` veya tema rengi
/// değişmedikçe widget ömrü boyunca korunur ve çizim [RepaintBoundary] ile
/// izole edilir.
///
/// Web/Angular Karşılığı: `color: var(--fg)` verilmiş bir kapsayıcı içine
/// sanitize edilerek basılan satır içi `<svg>`.
class QuestionFigure extends StatefulWidget {
  /// SVG metni (`questions.figure_svg`).
  final String svg;

  /// Doğal boyutun en fazla kaç katına büyütülebileceği (tablette daha okunur).
  final double maxScale;

  const QuestionFigure({super.key, required this.svg, this.maxScale = 1.35});

  @override
  State<QuestionFigure> createState() => _QuestionFigureState();
}

class _QuestionFigureState extends State<QuestionFigure> {
  SvgStringLoader? _loader;
  String? _cachedSvg;
  Color? _cachedColor;
  double? _cachedAspect;
  double? _cachedIntrinsic;

  void _syncLoader(Color onSurface) {
    if (_loader != null &&
        _cachedSvg == widget.svg &&
        _cachedColor == onSurface) {
      return;
    }
    _cachedSvg = widget.svg;
    _cachedColor = onSurface;
    _cachedAspect = figureSvgAspectRatio(widget.svg) ?? 4 / 3;
    _cachedIntrinsic = figureSvgIntrinsicWidth(widget.svg) ?? 320;
    _loader = SvgStringLoader(
      widget.svg,
      theme: SvgTheme(currentColor: onSurface),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!isSafeFigureSvg(widget.svg)) return const SizedBox.shrink();
    final onSurface = Theme.of(context).colorScheme.onSurface;
    _syncLoader(onSurface);

    final aspect = _cachedAspect!;
    final intrinsic = _cachedIntrinsic!;
    final loader = _loader!;

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.hasBoundedWidth
            ? math.min(constraints.maxWidth, intrinsic * widget.maxScale)
            : intrinsic;
        return Center(
          child: SizedBox(
            width: width,
            child: AspectRatio(
              aspectRatio: aspect,
              child: RepaintBoundary(
                child: SvgPicture(
                  loader,
                  fit: BoxFit.contain,
                  semanticsLabel: 'Soru şekli',
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Soru ekranındaki şekil kartı: ortak diyagram çerçevesi + "Büyüt" diyaloğu.
///
/// Diğer görsel kartlar (harita, iklim grafiği…) gibi [DiagramCardShell]
/// kullanır; soru metninin üstünde, büyük tablette yanında gösterilir.
class QuestionFigureCard extends StatelessWidget {
  final String svg;

  const QuestionFigureCard({super.key, required this.svg});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return DiagramCardShell(
      icon: PhosphorIconsRegular.compassTool,
      badgeLabel: 'Şekil',
      onZoom: () => showDiagramZoomDialog(
        context,
        icon: PhosphorIconsRegular.compassTool,
        iconColor: colorScheme.primary,
        title: 'Şekil',
        chartBuilder: (_) => QuestionFigure(svg: svg, maxScale: 3),
      ),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 14),
          child: QuestionFigure(svg: svg),
        ),
      ],
    );
  }
}
