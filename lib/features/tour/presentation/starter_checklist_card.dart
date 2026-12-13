import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:sinavist/features/flashcards/presentation/flashcards_screen.dart';
import 'package:sinavist/features/mistakes/presentation/mistakes_screen.dart';
import 'package:sinavist/features/score_calculator/presentation/kpss_score_calculator_screen.dart';
import 'package:sinavist/features/stats/data/models/quiz_session_record.dart';
import 'package:sinavist/features/stats/data/study_stats_notifier.dart';
import 'package:sinavist/features/tour/data/tour_progress.dart';
import 'package:sinavist/shared/widgets/kadro_badge.dart';
import 'package:sinavist/shared/widgets/tactile_card.dart';
import 'package:sinavist/shared/widgets/tugrul_avatar.dart';

/// Başlangıç görevlerinden biri.
@immutable
class StarterTask {
  final String id;
  final String title;
  final String subtitle;
  final IconData icon;
  final bool isDone;

  const StarterTask({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.isDone,
  });
}

/// Başlangıç görevlerinin listesini ve tamamlanma durumlarını üretir.
///
/// Konu testi ve deneme çözülme bilgisi test geçmişinden okunur; diğerleri
/// ilgili ekran açıldığında [TourProgressNotifier.markStarterTask] ile işaretlenir.
List<StarterTask> buildStarterTasks({
  required TourProgressState progress,
  required List<QuizSessionRecord> sessions,
}) {
  final hasTopicQuiz = sessions.any((s) => s.sessionMode == 'topic_quiz');
  final hasMockExam = sessions.any((s) => s.sessionMode == 'mock_exam');
  return [
    StarterTask(
      id: 'topic_quiz',
      title: 'İlk konu testinizi çözün',
      subtitle: 'Dersler sekmesinden bir konu seçin.',
      icon: PhosphorIconsRegular.books,
      isDone: hasTopicQuiz,
    ),
    StarterTask(
      id: StarterTaskIds.flashcards,
      title: 'Bilgi kartlarını deneyin',
      subtitle: 'Bir kartı çevirip "Biliyorum" veya "Tekrar Et" deyin.',
      icon: PhosphorIconsRegular.cards,
      isDone: progress.starterDone.contains(StarterTaskIds.flashcards),
    ),
    StarterTask(
      id: StarterTaskIds.mistakes,
      title: 'Yanlış defterinize göz atın',
      subtitle: 'Yanlış yaptığınız sorular burada birikir.',
      icon: PhosphorIconsRegular.notebook,
      isDone: progress.starterDone.contains(StarterTaskIds.mistakes),
    ),
    StarterTask(
      id: 'mock_exam',
      title: 'Bir deneme sınavı çözün',
      subtitle: 'Gerçek sınav süresiyle kendinizi ölçün.',
      icon: PhosphorIconsRegular.timer,
      isDone: hasMockExam,
    ),
    StarterTask(
      id: StarterTaskIds.calculator,
      title: 'Puanınızı hesaplayın',
      subtitle: 'Netlerinizle tahmini KPSS puanınızı görün.',
      icon: PhosphorIconsRegular.calculator,
      isDone: progress.starterDone.contains(StarterTaskIds.calculator),
    ),
  ];
}

/// Ana Sayfa'daki "Sınavist'i Keşfedin" kartı: yeni adaya uygulamanın
/// bölümlerini kullandırarak tanıtır. Kapatılabilir; yalnızca kurulumu bu
/// cihazda yapan yeni adaylarda görünür.
///
/// Web/Angular karşılığı: `<app-starter-checklist>` bileşeni.
class StarterChecklistCard extends ConsumerWidget {
  /// Kart görünürken çevresine eklenen boşluk (gizliyken yer kaplamaz).
  final EdgeInsets margin;

  const StarterChecklistCard({
    super.key,
    this.margin = const EdgeInsets.only(bottom: 16),
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progress = ref.watch(tourProgressProvider);
    if (!progress.isLoaded ||
        !progress.starterEnabled ||
        progress.starterDismissed) {
      return const SizedBox.shrink();
    }
    final sessions = ref.watch(
      studyStatsProvider.select((s) => s.sessionHistory),
    );
    final tasks = buildStarterTasks(progress: progress, sessions: sessions);
    final doneCount = tasks.where((t) => t.isDone).length;
    final allDone = doneCount == tasks.length;

    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    void dismiss() => ref.read(tourProgressProvider.notifier).dismissStarter();

    return Padding(
      padding: margin,
      child: TactileCard(
        key: const ValueKey('starter_checklist_card'),
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: colorScheme.tertiaryContainer,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  alignment: Alignment.center,
                  child: PhosphorIcon(
                    PhosphorIconsFill.compass,
                    color: colorScheme.tertiary,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    "Sınavist'i Keşfedin",
                    style: textTheme.titleMedium?.copyWith(
                      color: colorScheme.onSurface,
                    ),
                  ),
                ),
                KadroBadge(
                  label: '$doneCount/${tasks.length}',
                  backgroundColor: allDone
                      ? colorScheme.secondaryContainer
                      : colorScheme.surfaceContainerHighest,
                  foregroundColor: allDone
                      ? colorScheme.onSecondaryContainer
                      : colorScheme.onSurfaceVariant,
                ),
                IconButton(
                  key: const ValueKey('starter_checklist_close'),
                  tooltip: 'Kartı Kapat',
                  visualDensity: VisualDensity.compact,
                  onPressed: dismiss,
                  icon: PhosphorIcon(
                    PhosphorIconsRegular.x,
                    size: 18,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  minHeight: 6,
                  value: doneCount / tasks.length,
                ),
              ),
            ),
            const SizedBox(height: 6),
            if (allDone)
              _AllDoneRow(onDismiss: dismiss)
            else
              for (final task in tasks)
                _StarterTaskRow(
                  task: task,
                  onTap: task.isDone ? null : () => _openTask(context, task.id),
                ),
          ],
        ),
      ),
    );
  }

  static void _openTask(BuildContext context, String taskId) {
    final router = GoRouter.maybeOf(context);
    final navigator = Navigator.of(context, rootNavigator: true);
    switch (taskId) {
      case 'topic_quiz':
        router?.go('/lessons');
      case 'mock_exam':
        router?.go('/exams');
      case StarterTaskIds.flashcards:
        navigator.push(
          MaterialPageRoute(builder: (_) => const FlashcardsScreen()),
        );
      case StarterTaskIds.mistakes:
        navigator.push(
          MaterialPageRoute(builder: (_) => const MistakesScreen()),
        );
      case StarterTaskIds.calculator:
        navigator.push(
          MaterialPageRoute(builder: (_) => const KpssScoreCalculatorScreen()),
        );
    }
  }
}

class _StarterTaskRow extends StatelessWidget {
  final StarterTask task;
  final VoidCallback? onTap;

  const _StarterTaskRow({required this.task, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Semantics(
      button: onTap != null,
      label: task.isDone ? '${task.title}, tamamlandı' : task.title,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Row(
            children: [
              PhosphorIcon(
                task.isDone
                    ? PhosphorIconsFill.checkCircle
                    : PhosphorIconsRegular.circle,
                size: 22,
                color: task.isDone
                    ? colorScheme.secondary
                    : colorScheme.outline,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      task.title,
                      style: textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: task.isDone
                            ? colorScheme.onSurfaceVariant
                            : colorScheme.onSurface,
                        decoration: task.isDone
                            ? TextDecoration.lineThrough
                            : null,
                      ),
                    ),
                    if (!task.isDone)
                      Text(
                        task.subtitle,
                        style: textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              if (!task.isDone)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: PhosphorIcon(
                    PhosphorIconsRegular.caretRight,
                    size: 16,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AllDoneRow extends StatelessWidget {
  final VoidCallback onDismiss;

  const _AllDoneRow({required this.onDismiss});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(top: 6, right: 8),
      child: Row(
        children: [
          const TugrulAvatar(
            mood: TugrulMood.victory,
            size: 44,
            ringWidth: 2,
            hasShadow: false,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              "Tebrikler! Sınavist'in bütün bölümlerini keşfettiniz.",
              style: textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurface,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          TextButton(onPressed: onDismiss, child: const Text('Kapat')),
        ],
      ),
    );
  }
}
