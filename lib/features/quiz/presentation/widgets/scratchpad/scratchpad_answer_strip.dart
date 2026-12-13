import 'package:flutter/material.dart';
import 'package:sinavist/features/quiz/presentation/widgets/option_tile.dart';
import 'package:sinavist/features/quiz/presentation/widgets/scratchpad/scratchpad_workspace.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

/// Karalama kâğıdının alt cevap şeridi: Önceki, A–E şık hapları ve birincil
/// onay/ilerleme düğmesi (`TASK-194`, §2.8 & §4.9).
///
/// Web/Angular Karşılığı: `ScratchpadAnswerStrip` alt optik form bileşeni.
class ScratchpadAnswerStrip extends StatelessWidget {
  const ScratchpadAnswerStrip({
    super.key,
    required this.statuses,
    required this.eliminated,
    required this.selectionEnabled,
    required this.onSelect,
    required this.onToggleEliminate,
    required this.onPrevious,
    required this.primaryAction,
    required this.primaryIcon,
    required this.primaryLabel,
    required this.compact,
  });

  final List<OptionStatus> statuses;
  final Set<int> eliminated;
  final bool selectionEnabled;
  final ValueChanged<int> onSelect;
  final ValueChanged<int> onToggleEliminate;
  final VoidCallback? onPrevious;
  final VoidCallback? primaryAction;
  final IconData primaryIcon;
  final String primaryLabel;
  final bool compact;

  /// Uzun etiketi telefon için kısaltır (§2.8).
  static String shortLabelFor(String label) => switch (label) {
    'Cevabı Onayla' => 'Onayla',
    'Sonraki Soru' => 'Sonraki',
    'Testi Bitir ve Sonucu Gör' => 'Bitir',
    'Testi Tamamla' => 'Bitir',
    _ => label,
  };

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final buttonText = compact ? shortLabelFor(primaryLabel) : primaryLabel;

    return Container(
      key: ScratchpadKeys.answerStrip,
      height: compact ? 56 : 64,
      padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 12),
      decoration: BoxDecoration(
        color: cs.surface,
        border: Border(top: BorderSide(color: cs.outlineVariant)),
      ),
      child: Row(
        children: [
          IconButton.outlined(
            icon: const PhosphorIcon(PhosphorIconsBold.caretLeft, size: 18),
            tooltip: 'Önceki Soru',
            onPressed: onPrevious,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 320),
                child: Row(
                  children: [
                    for (var i = 0; i < statuses.length; i++)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          child: _AnswerPill(
                            key: ScratchpadKeys.pill(i),
                            letter: String.fromCharCode(65 + i),
                            status: statuses[i],
                            isEliminated: eliminated.contains(i),
                            compact: compact,
                            onTap: selectionEnabled ? () => onSelect(i) : null,
                            onLongPress: selectionEnabled
                                ? () => onToggleEliminate(i)
                                : null,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          FilledButton.icon(
            onPressed: primaryAction,
            icon: PhosphorIcon(primaryIcon, size: 18),
            label: Text(buttonText),
          ),
        ],
      ),
    );
  }
}

class _AnswerPill extends StatelessWidget {
  const _AnswerPill({
    super.key,
    required this.letter,
    required this.status,
    required this.isEliminated,
    required this.compact,
    required this.onTap,
    required this.onLongPress,
  });

  final String letter;
  final OptionStatus status;
  final bool isEliminated;
  final bool compact;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    final (Color bg, Color fg, Color? border) = switch (status) {
      OptionStatus.normal => (
        cs.surfaceContainerLow,
        cs.onSurfaceVariant,
        cs.outlineVariant,
      ),
      OptionStatus.selected => (cs.onSurface, cs.surface, null),
      OptionStatus.correct => (cs.secondary, cs.onSecondary, null),
      OptionStatus.wrong => (cs.error, cs.onError, null),
    };

    final pill = Material(
      color: bg,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        onLongPress: onLongPress,
        child: Container(
          height: compact ? 40 : 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: border != null
                ? Border.all(color: border, width: 1.5)
                : null,
          ),
          child: Text(
            letter,
            style: theme.textTheme.titleMedium?.copyWith(
              color: fg,
              fontWeight: FontWeight.w700,
              decoration: isEliminated ? TextDecoration.lineThrough : null,
            ),
          ),
        ),
      ),
    );

    return Semantics(
      button: onTap != null,
      selected: status == OptionStatus.selected,
      label: '$letter şıkkı',
      child: isEliminated ? Opacity(opacity: 0.45, child: pill) : pill,
    );
  }
}
