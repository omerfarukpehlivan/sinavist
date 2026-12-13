import 'package:flutter/material.dart';
import 'package:sinavist/features/quiz/data/models/scratchpad_prefs.dart';
import 'package:sinavist/features/quiz/data/scratchpad_rules.dart';
import 'package:sinavist/features/quiz/presentation/widgets/scratchpad/scratchpad_controller.dart';
import 'package:sinavist/features/quiz/presentation/widgets/scratchpad/scratchpad_painters.dart';
import 'package:sinavist/features/quiz/presentation/widgets/scratchpad/scratchpad_workspace.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

/// Karalama kâğıdının üst araç çubuğu (`TASK-194`, §2.7 & §4.8).
///
/// Genişliğe göre 3 düzene uyum sağlar: `>= 560` satır içi bağlam seçenekleri,
/// `360–559` açılır menülü sıkışık düzen, `< 360` Yinele eylemi `⋯` menüsüne taşınır.
///
/// Web/Angular Karşılığı: `ScratchpadToolbar` (`MenuAnchor` = Angular Material `mat-menu`).
class ScratchpadToolbar extends StatelessWidget {
  const ScratchpadToolbar({
    super.key,
    required this.controller,
    required this.compact,
    required this.onClose,
  });

  final ScratchpadController controller;
  final bool compact;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final palette = ScratchInkPalette.of(cs);

    return Container(
      key: ScratchpadKeys.toolbar,
      height: compact ? 48 : 52,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow,
        border: Border(bottom: BorderSide(color: cs.outlineVariant)),
      ),
      child: ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          return LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              final isInline = width >= 560;
              final isVeryNarrow = width < 360;
              final tool = controller.tool;
              final prefs = controller.prefs;
              final doc = controller.document;
              final page = controller.page;

              return Row(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _PenToolMenuButton(
                            controller: controller,
                            palette: palette,
                            selected: tool == ScratchTool.pen,
                            isInline: isInline,
                          ),
                          _ToolButton(
                            selected: tool == ScratchTool.highlighter,
                            icon: tool == ScratchTool.highlighter
                                ? PhosphorIconsFill.highlighter
                                : PhosphorIconsRegular.highlighter,
                            tooltip: 'Fosforlu kalem (H)',
                            onTap: () =>
                                controller.selectTool(ScratchTool.highlighter),
                          ),
                          _EraserToolMenuButton(
                            controller: controller,
                            selected: tool == ScratchTool.eraser,
                            isInline: isInline,
                          ),
                          if (isInline && tool == ScratchTool.pen) ...[
                            const SizedBox(
                              height: 24,
                              child: VerticalDivider(width: 12),
                            ),
                            _PenOptions(
                              controller: controller,
                              palette: palette,
                            ),
                          ] else if (isInline &&
                              tool == ScratchTool.eraser) ...[
                            const SizedBox(
                              height: 24,
                              child: VerticalDivider(width: 12),
                            ),
                            _EraserOptions(controller: controller),
                          ],
                          const SizedBox(
                            height: 24,
                            child: VerticalDivider(width: 12),
                          ),
                          IconButton(
                            icon: const PhosphorIcon(
                              PhosphorIconsRegular.arrowUUpLeft,
                              size: 20,
                            ),
                            tooltip: 'Geri al',
                            onPressed: page.canUndo ? controller.undo : null,
                          ),
                          if (!isVeryNarrow)
                            IconButton(
                              icon: const PhosphorIcon(
                                PhosphorIconsRegular.arrowUUpRight,
                                size: 20,
                              ),
                              tooltip: 'Yinele',
                              onPressed: page.canRedo ? controller.redo : null,
                            ),
                        ],
                      ),
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _PageMenuButton(
                        controller: controller,
                        isInline: isInline,
                        currentIndex: doc.currentPageIndex,
                        pageCount: doc.pages.length,
                      ),
                      _OverflowMenuButton(
                        controller: controller,
                        prefs: prefs,
                        isVeryNarrow: isVeryNarrow,
                        canRedo: page.canRedo,
                        isEmpty: page.isEmpty,
                      ),
                      IconButton(
                        icon: const PhosphorIcon(
                          PhosphorIconsRegular.x,
                          size: 20,
                        ),
                        tooltip: 'Karalama kâğıdını kapat',
                        onPressed: onClose,
                      ),
                    ],
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class _PenToolMenuButton extends StatelessWidget {
  const _PenToolMenuButton({
    required this.controller,
    required this.palette,
    required this.selected,
    required this.isInline,
  });

  final ScratchpadController controller;
  final ScratchInkPalette palette;
  final bool selected;
  final bool isInline;

  @override
  Widget build(BuildContext context) {
    return MenuAnchor(
      menuChildren: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: _PenOptions(controller: controller, palette: palette),
        ),
      ],
      builder: (context, menuController, child) {
        return _ToolButton(
          selected: selected,
          icon: selected
              ? PhosphorIconsFill.pencilSimpleLine
              : PhosphorIconsRegular.pencilSimpleLine,
          tooltip: 'Kalem (P)',
          badgeDotColor: palette.colorOf(controller.prefs.penInk),
          onTap: () {
            if (!selected) {
              controller.selectTool(ScratchTool.pen);
              return;
            }
            if (!isInline) {
              if (menuController.isOpen) {
                menuController.close();
              } else {
                menuController.open();
              }
            }
          },
        );
      },
    );
  }
}

class _EraserToolMenuButton extends StatelessWidget {
  const _EraserToolMenuButton({
    required this.controller,
    required this.selected,
    required this.isInline,
  });

  final ScratchpadController controller;
  final bool selected;
  final bool isInline;

  @override
  Widget build(BuildContext context) {
    return MenuAnchor(
      menuChildren: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: _EraserOptions(controller: controller),
        ),
      ],
      builder: (context, menuController, child) {
        return _ToolButton(
          selected: selected,
          icon: selected
              ? PhosphorIconsFill.eraser
              : PhosphorIconsRegular.eraser,
          tooltip: 'Silgi (S)',
          onTap: () {
            if (!selected) {
              controller.selectTool(ScratchTool.eraser);
              return;
            }
            if (!isInline) {
              if (menuController.isOpen) {
                menuController.close();
              } else {
                menuController.open();
              }
            }
          },
        );
      },
    );
  }
}

class _ToolButton extends StatelessWidget {
  const _ToolButton({
    required this.selected,
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.badgeDotColor,
  });

  final bool selected;
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final Color? badgeDotColor;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: tooltip,
      child: Tooltip(
        message: tooltip,
        child: Material(
          color: selected ? cs.primaryContainer : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onTap,
            child: SizedBox(
              width: 40,
              height: 40,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  PhosphorIcon(
                    icon,
                    size: 20,
                    color: selected
                        ? cs.onPrimaryContainer
                        : cs.onSurfaceVariant,
                  ),
                  if (badgeDotColor != null)
                    Positioned(
                      right: 6,
                      bottom: 6,
                      child: Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: badgeDotColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PenOptions extends StatelessWidget {
  const _PenOptions({required this.controller, required this.palette});

  final ScratchpadController controller;
  final ScratchInkPalette palette;

  static String _inkLabel(ScratchInk ink) => switch (ink) {
    ScratchInk.ink => 'Mürekkep',
    ScratchInk.blue => 'Mavi',
    ScratchInk.red => 'Kırmızı',
    ScratchInk.green => 'Yeşil',
  };

  static String _widthLabel(ScratchPenWidth w) => switch (w) {
    ScratchPenWidth.thin => 'İnce',
    ScratchPenWidth.medium => 'Orta',
    ScratchPenWidth.thick => 'Kalın',
  };

  static double _dotDiameter(ScratchPenWidth w) => switch (w) {
    ScratchPenWidth.thin => 4,
    ScratchPenWidth.medium => 7,
    ScratchPenWidth.thick => 12,
  };

  @override
  Widget build(BuildContext context) {
    final prefs = controller.prefs;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final ink in ScratchInk.values)
          _InkSwatch(
            color: palette.colorOf(ink),
            label: _inkLabel(ink),
            selected: prefs.penInk == ink,
            onTap: () => controller.setPenInk(ink),
          ),
        const SizedBox(width: 4),
        for (final width in ScratchPenWidth.values)
          _WidthDot(
            diameter: _dotDiameter(width),
            label: _widthLabel(width),
            selected: prefs.penWidth == width,
            onTap: () => controller.setPenWidth(width),
          ),
      ],
    );
  }
}

class _InkSwatch extends StatelessWidget {
  const _InkSwatch({
    required this.color,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final Color color;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Tooltip(
        message: label,
        child: InkResponse(
          onTap: onTap,
          radius: 18,
          child: SizedBox(
            width: 36,
            height: 36,
            child: Center(
              child: Container(
                width: 24,
                height: 24,
                padding: selected ? const EdgeInsets.all(2) : EdgeInsets.zero,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: selected
                      ? Border.all(color: cs.onSurface, width: 2)
                      : null,
                ),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WidthDot extends StatelessWidget {
  const _WidthDot({
    required this.diameter,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final double diameter;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Tooltip(
        message: label,
        child: Material(
          color: selected ? cs.surfaceContainerHighest : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: onTap,
            child: SizedBox(
              width: 28,
              height: 28,
              child: Center(
                child: Container(
                  width: diameter,
                  height: diameter,
                  decoration: BoxDecoration(
                    color: cs.onSurface,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _EraserOptions extends StatelessWidget {
  const _EraserOptions({required this.controller});

  final ScratchpadController controller;

  @override
  Widget build(BuildContext context) {
    final prefs = controller.prefs;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SegmentedButton<ScratchEraserMode>(
          showSelectedIcon: false,
          style: const ButtonStyle(
            visualDensity: VisualDensity.compact,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          segments: const [
            ButtonSegment(
              value: ScratchEraserMode.partial,
              label: Text('Kısmi'),
            ),
            ButtonSegment(
              value: ScratchEraserMode.stroke,
              label: Text('Tüm çizgi'),
            ),
          ],
          selected: {prefs.eraserMode},
          onSelectionChanged: (s) => controller.setEraserMode(s.first),
        ),
        if (prefs.eraserMode == ScratchEraserMode.partial) ...[
          const SizedBox(width: 8),
          SegmentedButton<ScratchEraserSize>(
            showSelectedIcon: false,
            style: const ButtonStyle(
              visualDensity: VisualDensity.compact,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            segments: const [
              ButtonSegment(
                value: ScratchEraserSize.small,
                label: Text('Küçük'),
              ),
              ButtonSegment(
                value: ScratchEraserSize.large,
                label: Text('Büyük'),
              ),
            ],
            selected: {prefs.eraserSize},
            onSelectionChanged: (s) => controller.setEraserSize(s.first),
          ),
        ],
      ],
    );
  }
}

class _PageMenuButton extends StatelessWidget {
  const _PageMenuButton({
    required this.controller,
    required this.isInline,
    required this.currentIndex,
    required this.pageCount,
  });

  final ScratchpadController controller;
  final bool isInline;
  final int currentIndex;
  final int pageCount;

  @override
  Widget build(BuildContext context) {
    final label = isInline
        ? 'Sayfa ${currentIndex + 1}/$pageCount'
        : '${currentIndex + 1}/$pageCount';
    return MenuAnchor(
      menuChildren: [
        for (var i = 0; i < pageCount; i++)
          MenuItemButton(
            leadingIcon: i == currentIndex
                ? const PhosphorIcon(PhosphorIconsRegular.check, size: 16)
                : const SizedBox(width: 16),
            onPressed: () => controller.goToPage(i),
            child: Text('Sayfa ${i + 1}'),
          ),
        const Divider(height: 1),
        MenuItemButton(
          leadingIcon: const PhosphorIcon(PhosphorIconsRegular.plus, size: 16),
          onPressed: controller.document.canAddPage
              ? () => controller.addPage()
              : null,
          child: const Text('Yeni sayfa'),
        ),
      ],
      builder: (context, menuController, child) {
        return Tooltip(
          message: 'Sayfalar',
          child: TextButton.icon(
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              minimumSize: const Size(0, 36),
            ),
            onPressed: () {
              if (menuController.isOpen) {
                menuController.close();
              } else {
                menuController.open();
              }
            },
            icon: const PhosphorIcon(PhosphorIconsRegular.files, size: 18),
            label: Text(label),
          ),
        );
      },
    );
  }
}

class _OverflowMenuButton extends StatelessWidget {
  const _OverflowMenuButton({
    required this.controller,
    required this.prefs,
    required this.isVeryNarrow,
    required this.canRedo,
    required this.isEmpty,
  });

  final ScratchpadController controller;
  final ScratchpadPrefs prefs;
  final bool isVeryNarrow;
  final bool canRedo;
  final bool isEmpty;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return MenuAnchor(
      menuChildren: [
        RadioMenuButton<ScratchBackground>(
          value: ScratchBackground.grid,
          groupValue: prefs.background,
          onChanged: (v) {
            if (v != null) controller.setBackground(v);
          },
          child: const Text('Kareli kâğıt'),
        ),
        RadioMenuButton<ScratchBackground>(
          value: ScratchBackground.ruled,
          groupValue: prefs.background,
          onChanged: (v) {
            if (v != null) controller.setBackground(v);
          },
          child: const Text('Çizgili kâğıt'),
        ),
        RadioMenuButton<ScratchBackground>(
          value: ScratchBackground.plain,
          groupValue: prefs.background,
          onChanged: (v) {
            if (v != null) controller.setBackground(v);
          },
          child: const Text('Düz kâğıt'),
        ),
        const Divider(height: 1),
        CheckboxMenuButton(
          value: prefs.stylusOnly,
          onChanged: (v) => controller.setStylusOnly(v ?? false),
          child: const Text('Yalnızca kalemle çiz'),
        ),
        CheckboxMenuButton(
          value: prefs.autoOpen,
          onChanged: (v) => controller.setAutoOpen(v ?? false),
          child: const Text('Matematikte otomatik aç (geniş ekran)'),
        ),
        const Divider(height: 1),
        if (isVeryNarrow)
          MenuItemButton(
            leadingIcon: const PhosphorIcon(
              PhosphorIconsRegular.arrowUUpRight,
              size: 18,
            ),
            onPressed: canRedo ? controller.redo : null,
            child: const Text('Yinele'),
          ),
        MenuItemButton(
          leadingIcon: PhosphorIcon(
            PhosphorIconsRegular.trash,
            size: 18,
            color: isEmpty ? cs.onSurface.withValues(alpha: 0.38) : cs.error,
          ),
          onPressed: isEmpty
              ? null
              : () {
                  controller.clearPage();
                  ScaffoldMessenger.of(context)
                    ..hideCurrentSnackBar()
                    ..showSnackBar(
                      SnackBar(
                        content: const Text('Sayfa temizlendi'),
                        action: SnackBarAction(
                          label: 'Geri Al',
                          onPressed: controller.undo,
                        ),
                        duration: const Duration(seconds: 4),
                      ),
                    );
                },
          child: Text(
            'Sayfayı temizle',
            style: TextStyle(
              color: isEmpty ? cs.onSurface.withValues(alpha: 0.38) : cs.error,
            ),
          ),
        ),
      ],
      builder: (context, menuController, child) {
        return IconButton(
          icon: const PhosphorIcon(
            PhosphorIconsRegular.dotsThreeVertical,
            size: 20,
          ),
          tooltip: 'Diğer seçenekler',
          onPressed: () {
            if (menuController.isOpen) {
              menuController.close();
            } else {
              menuController.open();
            }
          },
        );
      },
    );
  }
}
