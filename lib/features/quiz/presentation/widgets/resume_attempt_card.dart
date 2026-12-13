import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sinavist/core/theme/app_spacing.dart';
import 'package:sinavist/features/lessons/data/curriculum_registry.dart';
import 'package:sinavist/features/quiz/data/active_attempt_repository.dart';
import 'package:sinavist/features/quiz/data/models/active_attempt.dart';
import 'package:sinavist/features/quiz/data/models/quiz_mode.dart';
import 'package:sinavist/features/quiz/presentation/quiz_screen.dart';
import 'package:sinavist/shared/widgets/kadro_confirm_dialog.dart';
import 'package:sinavist/shared/widgets/tactile_card.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

/// "Kaldığınız yerden devam edin" kartı (`TASK-187`).
///
/// Yarım kalan test varsa (bu cihazda veya aynı hesapla başka cihazda/webde
/// başlanmış) gösterilir; yoksa hiç yer kaplamaz.
/// Web/Angular karşılığı: `*ngIf="draft$ | async as draft"` ile gösterilen bir
/// taslak bildirimi bileşeni.
class ResumeAttemptCard extends ConsumerWidget {
  /// Kartın altına eklenecek boşluk (yalnızca kart görünürken).
  final double bottomSpacing;

  const ResumeAttemptCard({super.key, this.bottomSpacing = AppSpacing.md});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final attempt = ref.watch(activeAttemptProvider).value;
    final family = readOrWatchExamSelection(ref).family;
    // Başka sınav ailesinde başlanmış yarım test burada gösterilmez (`TASK-203`).
    if (attempt == null || !attempt.belongsToFamily(family.key)) {
      return const SizedBox.shrink();
    }

    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final total = attempt.questionIds.length;
    final remaining = attempt.remainingSeconds;
    final details = <String>[
      '${attempt.answeredCount} / $total soru cevaplandı',
      if (remaining != null) '${(remaining / 60).ceil()} dk kaldı',
      if (attempt.platform == 'web') 'webde başlandı',
    ];

    return Padding(
      padding: EdgeInsets.only(bottom: bottomSpacing),
      child: TactileCard(
        backgroundColor: colorScheme.secondaryContainer,
        borderColor: colorScheme.secondary.withAlpha(120),
        lipColor: colorScheme.secondary.withAlpha(160),
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  PhosphorIconsRegular.clockCounterClockwise,
                  color: colorScheme.onSecondaryContainer,
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    'Kaldığınız yerden devam edin',
                    style: textTheme.titleSmall?.copyWith(
                      color: colorScheme.onSecondaryContainer,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xxs),
            Text(
              attempt.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: textTheme.bodyLarge?.copyWith(
                color: colorScheme.onSecondaryContainer,
              ),
            ),
            Text(
              details.join(' · '),
              style: textTheme.bodySmall?.copyWith(
                color: colorScheme.onSecondaryContainer,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: [
                FilledButton.icon(
                  onPressed: () => openActiveAttempt(context, ref, attempt),
                  icon: const Icon(PhosphorIconsRegular.play),
                  label: const Text('Devam et'),
                ),
                TextButton(
                  onPressed: () => _discard(context, ref, attempt),
                  child: const Text('Bu testi bırak'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _discard(
    BuildContext context,
    WidgetRef ref,
    ActiveAttempt attempt,
  ) async {
    final ok = await KadroConfirmDialog.confirm(
      context,
      title: 'Yarım test silinsin mi?',
      message:
          '"${attempt.title}" testindeki cevaplarınız bu cihazdan ve hesabınızdan '
          'silinir. Bu işlem geri alınamaz.',
      confirmLabel: 'Sil',
      isDestructive: true,
    );
    if (!ok) return;
    await const ActiveAttemptRepository().clear(attempt.attemptId);
    ref.invalidate(activeAttemptProvider);
  }
}

/// Yarım testin sorularını yükleyip test ekranını kaldığı sorudan açar.
Future<void> openActiveAttempt(
  BuildContext context,
  WidgetRef ref,
  ActiveAttempt attempt,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context, rootNavigator: true);
  final questions = await const ActiveAttemptRepository().loadQuestions(
    attempt,
  );
  if (!context.mounted) return;
  if (questions == null || questions.isEmpty) {
    messenger.showSnackBar(
      const SnackBar(
        content: Text(
          'Bu testin soruları şu an yüklenemedi. İnternet bağlantınızı kontrol '
          'edip tekrar deneyin.',
        ),
      ),
    );
    return;
  }
  await navigator.push(
    MaterialPageRoute<void>(
      builder: (_) => QuizScreen(
        questions: questions,
        resumeAttempt: attempt,
        customTitle: attempt.title,
        lessonFilter: attempt.contextString('lesson'),
        topicFilter: attempt.contextString('topic'),
        topicTestNumber: attempt.contextInt('topic_test_number'),
        mockExamNumber: attempt.contextInt('mock_exam_number'),
        isBranchMock: attempt.context['is_branch_mock'] == true,
        taskId: attempt.contextString('task_id'),
        mode: attempt.isExamMode ? QuizMode.exam : QuizMode.learning,
      ),
    ),
  );
  if (context.mounted) ref.invalidate(activeAttemptProvider);
}
