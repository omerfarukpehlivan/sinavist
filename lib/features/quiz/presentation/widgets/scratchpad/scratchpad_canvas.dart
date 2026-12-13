import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:sinavist/features/quiz/presentation/widgets/scratchpad/scratchpad_controller.dart';
import 'package:sinavist/features/quiz/presentation/widgets/scratchpad/scratchpad_painters.dart';

/// Çizim yüzeyi. `Listener` ham işaretçi olaylarını kullanır (`GestureDetector`'ın
/// 18 px kaydırma eşiği çizginin başını yutardı).
///
/// Web/Angular Karşılığı: `<canvas>` üzerinde `pointerdown/move/up` dinleyicisi.
class ScratchpadCanvas extends StatefulWidget {
  const ScratchpadCanvas({super.key, required this.controller});

  final ScratchpadController controller;

  @override
  State<ScratchpadCanvas> createState() => _ScratchpadCanvasState();
}

class _ScratchpadCanvasState extends State<ScratchpadCanvas> {
  final ScratchInkCache _cache = ScratchInkCache();
  int? _activePointer;

  @override
  void dispose() {
    _cache.dispose();
    super.dispose();
  }

  void _onDown(PointerDownEvent e) {
    if (_activePointer != null) return; // tek işaretçi kuralı
    if (e.kind == PointerDeviceKind.mouse && e.buttons != kPrimaryMouseButton) {
      return;
    }
    if (widget.controller.beginStroke(e.localPosition, kind: e.kind)) {
      _activePointer = e.pointer;
    }
  }

  void _onMove(PointerMoveEvent e) {
    if (e.pointer == _activePointer) {
      widget.controller.extendStroke(e.localPosition);
    }
  }

  void _onUp(PointerUpEvent e) {
    if (e.pointer != _activePointer) return;
    _activePointer = null;
    widget.controller.endStroke();
  }

  void _onCancel(PointerCancelEvent e) {
    if (e.pointer != _activePointer) return;
    _activePointer = null;
    widget.controller.cancelStroke();
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final palette = ScratchInkPalette.of(Theme.of(context).colorScheme);
    return Semantics(
      label: 'Karalama alanı',
      hint: 'Parmağınızla veya kalemle yazın',
      child: ClipRect(
        child: RepaintBoundary(
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _onDown,
            onPointerMove: _onMove,
            onPointerUp: _onUp,
            onPointerCancel: _onCancel,
            child: Stack(
              fit: StackFit.expand,
              children: [
                ListenableBuilder(
                  listenable: controller,
                  builder: (context, _) => CustomPaint(
                    painter: ScratchpadPaperPainter(
                      background: controller.prefs.background,
                      palette: palette,
                    ),
                  ),
                ),
                CustomPaint(
                  painter: ScratchpadInkPainter(
                    controller: controller,
                    page: controller.page,
                    cache: _cache,
                    palette: palette,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
