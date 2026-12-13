import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sinavist/core/utils/exam_calendar_utils.dart';
import 'package:sinavist/core/utils/responsive_layout.dart';
import 'package:sinavist/features/exams/data/models/exam_selection.dart';
import 'package:sinavist/features/lessons/data/curriculum_registry.dart';
import 'package:sinavist/features/planner/data/study_planner_notifier.dart';
import 'package:sinavist/features/profile/data/user_preferences_notifier.dart';
import 'package:sinavist/shared/widgets/adaptive_overlay.dart';
import 'package:sinavist/shared/widgets/exam_target_picker_view.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

/// Kullanıcının hazırlandığı KPSS / MEB-AGS sınavını ve tüm boyutlarını
/// seçmesini veya değiştirmesini sağlayan alt menü (Bottom Sheet).
///
/// Web/Angular Karşılığı: Çok boyutlu `ExamSelection` seçicisini barındıran
/// `TargetExamSelectorModalComponent`.
class TargetExamSelectorBottomSheet extends ConsumerStatefulWidget {
  final KpssExamTarget? selectedTarget;
  final ExamSelection? selectedSelection;
  final bool returnExamSelection;

  const TargetExamSelectorBottomSheet({
    super.key,
    this.selectedTarget,
    this.selectedSelection,
    this.returnExamSelection = false,
  });

  /// Eski tek boyutlu `KpssExamTarget` sözleşmesiyle geriye dönük uyumlu modal açıcı.
  static Future<KpssExamTarget?> show(
    BuildContext context, {
    KpssExamTarget? currentTarget,
  }) {
    return AdaptiveOverlay.showModal<KpssExamTarget>(
      context: context,
      dialogMaxWidth: 680,
      builder: (_) => TargetExamSelectorBottomSheet(
        selectedTarget: currentTarget,
        returnExamSelection: false,
      ),
    );
  }

  /// Çok boyutlu [ExamSelection] sonucu döndüren modern modal açıcı.
  static Future<ExamSelection?> showSelection(
    BuildContext context, {
    ExamSelection? currentSelection,
  }) {
    return AdaptiveOverlay.showModal<ExamSelection>(
      context: context,
      dialogMaxWidth: 680,
      builder: (_) => TargetExamSelectorBottomSheet(
        selectedSelection: currentSelection,
        returnExamSelection: true,
      ),
    );
  }

  /// Seçilen çok boyutlu [ExamSelection] değerini tercih ve çalışma
  /// planlayıcısı arasında kayıpsız senkronize eder.
  static void applySelection(
    WidgetRef ref,
    ExamSelection selection, {
    bool? ekpssHealthDataConsent,
  }) {
    final prevPrefs = ref.read(userPreferencesProvider);
    ref
        .read(userPreferencesProvider.notifier)
        .setExamSelection(
          selection,
          ekpssHealthDataConsent: ekpssHealthDataConsent,
        );

    if (prevPrefs.hasActiveStudyProgram &&
        selection.scopeKey != prevPrefs.examSelection.scopeKey) {
      final newCurriculum = CurriculumRegistry.resolve(selection);
      ref
          .read(studyPlannerProvider.notifier)
          .adaptCurriculumScope(
            newSelection: selection,
            newCurriculum: newCurriculum,
            pace: prevPrefs.studyProgramPace,
          );
    }
  }

  @override
  ConsumerState<TargetExamSelectorBottomSheet> createState() =>
      _TargetExamSelectorBottomSheetState();
}

class _TargetExamSelectorBottomSheetState
    extends ConsumerState<TargetExamSelectorBottomSheet> {
  late ExamSelection _draftSelection;
  late bool _ekpssConsent;

  @override
  void initState() {
    super.initState();
    final prefs = ref.read(userPreferencesProvider);
    _draftSelection =
        widget.selectedSelection ??
        (widget.selectedTarget != null
            ? ExamSelection.fromLegacyTarget(widget.selectedTarget!)
            : prefs.examSelection);
    // KVKK m.6: yalnızca daha önce açık rıza verilmişse işaretli başlar; yeni seçimde asla ön işaretli değildir.
    _ekpssConsent =
        prefs.examSelection.family == KpssExamFamily.ekpss &&
        prefs.ekpssHealthDataConsent;
  }

  void _applyAndClose(ExamSelection selection) {
    final isEkpss = selection.family == KpssExamFamily.ekpss;
    if (isEkpss && !_ekpssConsent) return;
    TargetExamSelectorBottomSheet.applySelection(
      ref,
      selection,
      ekpssHealthDataConsent: isEkpss ? _ekpssConsent : null,
    );
    final legacy = selection.toLegacyTarget();

    Navigator.of(context)
        .pop<Object>(widget.returnExamSelection ? selection : legacy);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final textTheme = theme.textTheme;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.85;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          14,
          20,
          MediaQuery.of(context).viewInsets.bottom + 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!ResponsiveBreakpoints.usesDialogOverlay(context)) ...[
              const KadroSheetHandle(),
              const SizedBox(height: 14),
            ],

            // Başlık ve Açıklama
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'KPSS Sınav Hedefini Seçin',
                        style: textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Müfredatınız, geri sayım sayacınız ve çalışma planınız bu seçime göre kurulur.',
                        style: textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const PhosphorIcon(PhosphorIconsRegular.x, size: 20),
                  tooltip: 'Kapat',
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Kaydırılabilir Çok Boyutlu Seçim Alanı
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ExamTargetPickerView(
                      value: _draftSelection,
                      ekpssConsentGranted: _ekpssConsent,
                      onEkpssConsentChanged: (granted) =>
                          setState(() => _ekpssConsent = granted),
                      onChanged: (next) => setState(() {
                        if (next.family == KpssExamFamily.ekpss &&
                            _draftSelection.family != KpssExamFamily.ekpss) {
                          _ekpssConsent = false;
                        }
                        _draftSelection = next;
                      }),
                    ),
                    const SizedBox(height: 6),

                    // ÖSYM Resmi Takvim Bilgilendirme Notu
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: colorScheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: colorScheme.outlineVariant),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          PhosphorIcon(
                            PhosphorIconsRegular.info,
                            size: 16,
                            color: colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              KpssExamTarget.osymDisclaimer,
                              style: textTheme.bodySmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                                height: 1.35,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              key: const ValueKey('exam_selector_confirm_button'),
              onPressed:
                  (_draftSelection.family == KpssExamFamily.ekpss &&
                      !_ekpssConsent)
                  ? null
                  : () => _applyAndClose(_draftSelection),
              icon: const PhosphorIcon(PhosphorIconsFill.checkCircle, size: 18),
              label: const Text('Seçili Sınav Hedefini Uygula'),
            ),
          ],
        ),
      ),
    );
  }
}
