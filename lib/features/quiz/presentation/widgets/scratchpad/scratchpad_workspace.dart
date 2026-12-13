import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sinavist/features/quiz/data/scratchpad_rules.dart';
import 'package:sinavist/features/quiz/presentation/widgets/scratchpad/scratchpad_canvas.dart';
import 'package:sinavist/features/quiz/presentation/widgets/scratchpad/scratchpad_controller.dart';
import 'package:sinavist/features/quiz/presentation/widgets/scratchpad/scratchpad_toolbar.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

/// Karalama kâğıdı bileşenlerinin test ve erişilebilirlik anahtarları (`TASK-194`).
abstract final class ScratchpadKeys {
  static const sideBySide = ValueKey<String>('scratch-layout-sideBySide');
  static const stacked = ValueKey<String>('scratch-layout-stacked');
  static const phone = ValueKey<String>('scratch-layout-phone');
  static const canvas = ValueKey<String>('scratch-canvas');
  static const toolbar = ValueKey<String>('scratch-toolbar');
  static const answerStrip = ValueKey<String>('scratch-answer-strip');
  static const entryButton = ValueKey<String>('scratch-entry-button');
  static const questionToggle = ValueKey<String>('scratch-question-toggle');
  static ValueKey<String> pill(int i) => ValueKey<String>('scratch-pill-$i');
}

/// Soru paneli, araç çubuğu, çizim kâğıdı ve cevap şeridini 3 duyarlı düzende
/// birleştiren çalışma alanı (`TASK-194`, §4.9).
///
/// Web/Angular Karşılığı: `ScratchpadOverlay` tam ekran katman bileşeni.
class ScratchpadWorkspace extends StatefulWidget {
  const ScratchpadWorkspace({
    super.key,
    required this.controller,
    required this.layout,
    required this.questionId,
    required this.questionNumberLabel,
    required this.previewText,
    required this.questionContent,
    required this.answerStrip,
    required this.answerRevealed,
    required this.explanationKey,
    required this.onClose,
  });

  final ScratchpadController controller;
  final ScratchpadLayout layout;
  final String questionId;
  final String questionNumberLabel;
  final String previewText;
  final Widget questionContent;
  final Widget answerStrip;
  final bool answerRevealed;
  final GlobalKey explanationKey;
  final VoidCallback onClose;

  @override
  State<ScratchpadWorkspace> createState() => _ScratchpadWorkspaceState();
}

class _ScratchpadWorkspaceState extends State<ScratchpadWorkspace> {
  late bool _expanded;

  @override
  void initState() {
    super.initState();
    widget.controller.attach(widget.questionId);
    _expanded = widget.layout != ScratchpadLayout.phone;
    widget.controller.onFirstStylusDetected = _showStylusSnackBar;
  }

  @override
  void didUpdateWidget(covariant ScratchpadWorkspace oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.onFirstStylusDetected = null;
      widget.controller.onFirstStylusDetected = _showStylusSnackBar;
    }
    if (oldWidget.questionId != widget.questionId) {
      widget.controller.attach(widget.questionId);
      _expanded = true;
    }
    if (!oldWidget.answerRevealed && widget.answerRevealed) {
      _expanded = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final ctx = widget.explanationKey.currentContext;
        if (ctx != null) {
          Scrollable.ensureVisible(
            ctx,
            duration: const Duration(milliseconds: 250),
            alignment: 0.1,
          );
        }
      });
    }
    if (oldWidget.layout != widget.layout &&
        widget.layout == ScratchpadLayout.sideBySide) {
      _expanded = true;
    }
  }

  @override
  void dispose() {
    widget.controller.onFirstStylusDetected = null;
    super.dispose();
  }

  void _showStylusSnackBar() {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Kalem algılandı: parmak ve avuç dokunuşları artık çizmez. ⋯ menüsünden değiştirebilirsiniz.',
        ),
        duration: Duration(seconds: 5),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final toolbar = ScratchpadToolbar(
      controller: widget.controller,
      compact: widget.layout == ScratchpadLayout.phone,
      onClose: widget.onClose,
    );
    final canvas = ScratchpadCanvas(
      key: ScratchpadKeys.canvas,
      controller: widget.controller,
    );
    final scroll = SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: widget.questionContent,
    );
    final header = _ScratchQuestionHeader(
      expanded: _expanded,
      numberLabel: widget.questionNumberLabel,
      previewText: widget.previewText,
      onToggle: () => setState(() => _expanded = !_expanded),
    );

    final body = switch (widget.layout) {
      ScratchpadLayout.sideBySide => _SideBySideScratchLayout(
        key: ScratchpadKeys.sideBySide,
        scroll: scroll,
        toolbar: toolbar,
        canvas: canvas,
        answerStrip: widget.answerStrip,
      ),
      ScratchpadLayout.stacked => _StackedScratchLayout(
        key: ScratchpadKeys.stacked,
        expanded: _expanded,
        header: header,
        scroll: scroll,
        toolbar: toolbar,
        canvas: canvas,
        answerStrip: widget.answerStrip,
      ),
      ScratchpadLayout.phone => _PhoneScratchLayout(
        key: ScratchpadKeys.phone,
        expanded: _expanded,
        header: header,
        scroll: scroll,
        toolbar: toolbar,
        canvas: canvas,
        answerStrip: widget.answerStrip,
        onCollapse: () => setState(() => _expanded = false),
      ),
    };

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyP): () =>
            widget.controller.selectTool(ScratchTool.pen),
        const SingleActivator(LogicalKeyboardKey.keyH): () =>
            widget.controller.selectTool(ScratchTool.highlighter),
        const SingleActivator(LogicalKeyboardKey.keyS): () =>
            widget.controller.selectTool(ScratchTool.eraser),
        const SingleActivator(LogicalKeyboardKey.keyZ, control: true):
            widget.controller.undo,
        const SingleActivator(LogicalKeyboardKey.keyZ, meta: true):
            widget.controller.undo,
        const SingleActivator(
          LogicalKeyboardKey.keyZ,
          control: true,
          shift: true,
        ): widget.controller.redo,
        const SingleActivator(LogicalKeyboardKey.keyZ, meta: true, shift: true):
            widget.controller.redo,
        const SingleActivator(LogicalKeyboardKey.keyY, control: true):
            widget.controller.redo,
        const SingleActivator(LogicalKeyboardKey.escape): widget.onClose,
      },
      child: Focus(autofocus: true, child: body),
    );
  }
}

class _SideBySideScratchLayout extends StatelessWidget {
  const _SideBySideScratchLayout({
    super.key,
    required this.scroll,
    required this.toolbar,
    required this.canvas,
    required this.answerStrip,
  });

  final Widget scroll;
  final Widget toolbar;
  final Widget canvas;
  final Widget answerStrip;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final panelWidth = ScratchpadRules.sideBySidePanelWidth(
          constraints.maxWidth,
        );
        return Row(
          children: [
            SizedBox(
              width: panelWidth,
              child: ColoredBox(color: cs.surface, child: scroll),
            ),
            const VerticalDivider(width: 1),
            Expanded(
              child: Column(
                children: [
                  toolbar,
                  Expanded(child: canvas),
                  answerStrip,
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _StackedScratchLayout extends StatelessWidget {
  const _StackedScratchLayout({
    super.key,
    required this.expanded,
    required this.header,
    required this.scroll,
    required this.toolbar,
    required this.canvas,
    required this.answerStrip,
  });

  final bool expanded;
  final Widget header;
  final Widget scroll;
  final Widget toolbar;
  final Widget canvas;
  final Widget answerStrip;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final panelHeight = ScratchpadRules.stackedPanelHeight(
          constraints.maxHeight,
        );
        return Column(
          children: [
            if (expanded)
              SizedBox(
                height: panelHeight,
                child: Column(
                  children: [
                    header,
                    Expanded(child: scroll),
                  ],
                ),
              )
            else
              header,
            const Divider(height: 1),
            toolbar,
            Expanded(child: canvas),
            answerStrip,
          ],
        );
      },
    );
  }
}

class _PhoneScratchLayout extends StatelessWidget {
  const _PhoneScratchLayout({
    super.key,
    required this.expanded,
    required this.header,
    required this.scroll,
    required this.toolbar,
    required this.canvas,
    required this.answerStrip,
    required this.onCollapse,
  });

  final bool expanded;
  final Widget header;
  final Widget scroll;
  final Widget toolbar;
  final Widget canvas;
  final Widget answerStrip;
  final VoidCallback onCollapse;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxOverlayHeight = ScratchpadRules.phoneOverlayMaxHeight(
          constraints.maxHeight,
        );
        return Column(
          children: [
            header,
            Expanded(
              child: Stack(
                children: [
                  Column(
                    children: [
                      toolbar,
                      Expanded(child: canvas),
                    ],
                  ),
                  if (expanded) ...[
                    Positioned.fill(
                      child: GestureDetector(
                        onTap: onCollapse,
                        child: ColoredBox(
                          color: cs.scrim.withValues(alpha: 0.32),
                        ),
                      ),
                    ),
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxHeight: maxOverlayHeight,
                        ),
                        child: Material(
                          color: cs.surface,
                          elevation: 3,
                          child: scroll,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            answerStrip,
          ],
        );
      },
    );
  }
}

class _ScratchQuestionHeader extends StatelessWidget {
  const _ScratchQuestionHeader({
    required this.expanded,
    required this.numberLabel,
    required this.previewText,
    required this.onToggle,
  });

  final bool expanded;
  final String numberLabel;
  final String previewText;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Material(
      color: cs.surfaceContainerLow,
      child: InkWell(
        onTap: onToggle,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 6, 4, 6),
          child: Row(
            children: [
              Expanded(
                child: expanded
                    ? Text(
                        numberLabel,
                        style: theme.textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: cs.onSurfaceVariant,
                        ),
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            numberLabel.toUpperCase(),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: cs.primary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            previewText,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium,
                          ),
                        ],
                      ),
              ),
              IconButton(
                key: ScratchpadKeys.questionToggle,
                icon: PhosphorIcon(
                  expanded
                      ? PhosphorIconsRegular.caretUp
                      : PhosphorIconsRegular.caretDown,
                ),
                tooltip: expanded ? 'Soruyu gizle' : 'Soruyu göster',
                onPressed: onToggle,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
