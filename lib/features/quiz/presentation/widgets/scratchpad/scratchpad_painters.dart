import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:sinavist/features/quiz/data/models/scratchpad_document.dart';
import 'package:sinavist/features/quiz/data/scratchpad_rules.dart';
import 'package:sinavist/features/quiz/presentation/widgets/scratchpad/scratchpad_controller.dart';

/// Tema renklerinden üretilen çizim paleti (§3.5). Değer eşitliği önbellek anahtarıdır.
///
/// Web/Angular Karşılığı: CSS değişkenlerinden okunan `readScratchPalette`.
@immutable
class ScratchInkPalette {
  const ScratchInkPalette({
    required this.ink,
    required this.blue,
    required this.red,
    required this.green,
    required this.highlighter,
    required this.paper,
    required this.gridLine,
  });

  factory ScratchInkPalette.of(ColorScheme cs) => ScratchInkPalette(
    ink: cs.onSurface,
    blue: cs.primary,
    red: cs.error,
    green: cs.secondary,
    highlighter: cs.tertiary,
    paper: cs.surface,
    gridLine: cs.outlineVariant.withValues(alpha: 0.6),
  );

  final Color ink;
  final Color blue;
  final Color red;
  final Color green;
  final Color highlighter;
  final Color paper;
  final Color gridLine;

  Color colorOf(ScratchInk i) => switch (i) {
    ScratchInk.ink => ink,
    ScratchInk.blue => blue,
    ScratchInk.red => red,
    ScratchInk.green => green,
  };

  @override
  bool operator ==(Object other) =>
      other is ScratchInkPalette &&
      other.ink == ink &&
      other.blue == blue &&
      other.red == red &&
      other.green == green &&
      other.highlighter == highlighter &&
      other.paper == paper &&
      other.gridLine == gridLine;

  @override
  int get hashCode =>
      Object.hash(ink, blue, red, green, highlighter, paper, gridLine);
}

/// §3.6 ikinci dereceden Bézier orta nokta yumuşatması.
///
/// Web/Angular Karşılığı: HTML `<canvas>` 2D `traceSmoothPath`.
Path buildSmoothPath(List<Offset> pts) {
  final path = Path()..moveTo(pts.first.dx, pts.first.dy);
  if (pts.length == 2) return path..lineTo(pts[1].dx, pts[1].dy);
  for (var i = 1; i < pts.length - 1; i++) {
    final mid = Offset.lerp(pts[i], pts[i + 1], 0.5)!;
    path.quadraticBezierTo(pts[i].dx, pts[i].dy, mid.dx, mid.dy);
  }
  return path..lineTo(pts.last.dx, pts.last.dy);
}

/// Tek bir [ScratchStroke] çizgisini [Canvas] üzerine çizer (§3.6).
void paintScratchStroke(
  Canvas canvas,
  ScratchStroke s,
  ScratchInkPalette palette,
) {
  if (s.points.isEmpty) return;
  final paint = Paint()
    ..isAntiAlias = true
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..strokeWidth = s.width;
  switch (s.tool) {
    case ScratchTool.pen:
      paint.color = palette.colorOf(s.ink);
    case ScratchTool.highlighter:
      paint.color = palette.highlighter.withValues(
        alpha: ScratchpadSpec.highlighterOpacity,
      );
    case ScratchTool.eraser:
      paint
        ..blendMode = BlendMode.clear
        ..color = palette.ink; // clear modunda renk yok sayılır
  }
  if (s.points.length == 1) {
    canvas.drawCircle(
      s.points.first,
      s.width / 2,
      paint..style = PaintingStyle.fill,
    );
    return;
  }
  canvas.drawPath(buildSmoothPath(s.points), paint);
}

/// Kaydedilmiş çizgilerin `ui.Picture` önbelleği. Sayfa, revizyon, palet veya
/// geçici silme kümesi değişince yeniden kaydedilir. Canvas State'i sahiplenir ve dispose eder.
class ScratchInkCache {
  ui.Picture? _picture;
  ScratchPage? _page;
  int _revision = -1;
  int _eraseVersion = -1;
  ScratchInkPalette? _palette;

  ui.Picture resolve(
    ScratchPage page,
    ScratchInkPalette palette,
    Set<String> hidden,
    int eraseVersion,
  ) {
    final cached = _picture;
    if (cached != null &&
        identical(page, _page) &&
        page.revision == _revision &&
        palette == _palette &&
        eraseVersion == _eraseVersion) {
      return cached;
    }
    cached?.dispose();
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    for (final s in page.strokes) {
      if (!hidden.contains(s.id)) paintScratchStroke(canvas, s, palette);
    }
    _page = page;
    _revision = page.revision;
    _palette = palette;
    _eraseVersion = eraseVersion;
    return _picture = recorder.endRecording();
  }

  void dispose() {
    _picture?.dispose();
    _picture = null;
  }
}

/// Kâğıt + ızgara boyacısı. Yalnızca arka plan / palet değişince boyanır.
///
/// Web/Angular Karşılığı: HTML `<canvas>` arka plan katmanı.
class ScratchpadPaperPainter extends CustomPainter {
  const ScratchpadPaperPainter({
    required this.background,
    required this.palette,
  });

  final ScratchBackground background;
  final ScratchInkPalette palette;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = palette.paper);
    final line = Paint()
      ..color = palette.gridLine
      ..strokeWidth = 1;
    if (background == ScratchBackground.grid) {
      for (double x = 0; x <= size.width; x += ScratchpadSpec.gridSpacing) {
        canvas.drawLine(Offset(x, 0), Offset(x, size.height), line);
      }
      for (double y = 0; y <= size.height; y += ScratchpadSpec.gridSpacing) {
        canvas.drawLine(Offset(0, y), Offset(size.width, y), line);
      }
    } else if (background == ScratchBackground.ruled) {
      for (double y = 0; y <= size.height; y += ScratchpadSpec.ruledSpacing) {
        canvas.drawLine(Offset(0, y), Offset(size.width, y), line);
      }
    }
  }

  @override
  bool shouldRepaint(ScratchpadPaperPainter old) =>
      old.background != background || old.palette != palette;
}

/// Mürekkep katmanı: önbellekli resim + canlı çizgi, tek `saveLayer` içinde
/// (silgi yalnızca mürekkebi siler, kâğıt desenine dokunmaz).
///
/// Web/Angular Karşılığı: HTML `<canvas>` mürekkep katmanı (`destination-out`).
class ScratchpadInkPainter extends CustomPainter {
  ScratchpadInkPainter({
    required this.controller,
    required this.page,
    required this.cache,
    required this.palette,
  }) : super(repaint: controller.liveRevision);

  final ScratchpadController controller;
  final ScratchPage page; // yalnızca shouldRepaint karşılaştırması için
  final ScratchInkCache cache;
  final ScratchInkPalette palette;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.saveLayer(Offset.zero & size, Paint());
    canvas.drawPicture(
      cache.resolve(
        controller.page,
        palette,
        controller.pendingErase,
        controller.pendingEraseVersion,
      ),
    );
    final live = controller.liveStroke;
    if (live != null) paintScratchStroke(canvas, live, palette);
    canvas.restore();
  }

  @override
  bool shouldRepaint(ScratchpadInkPainter old) =>
      !identical(old.page, page) ||
      old.palette != palette ||
      old.controller != controller ||
      old.cache != cache;
}
