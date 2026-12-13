import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sinavist/shared/widgets/kadro_badge.dart';
import 'package:sinavist/app/router.dart';
import 'package:sinavist/core/widgets/test_pdf_export_sheet.dart';
import 'package:sinavist/core/theme/app_spacing.dart';
import 'package:sinavist/core/utils/leitner_scheduler.dart';
import 'package:sinavist/core/utils/responsive_layout.dart';
import 'package:sinavist/features/flashcards/presentation/flashcards_screen.dart';
import 'package:sinavist/features/lessons/data/curriculum_registry.dart';
import 'package:sinavist/features/mistakes/data/mistake_repository.dart';
import 'package:sinavist/features/mistakes/data/models/mistake_review_entry.dart';
import 'package:sinavist/features/planner/data/models/study_task.dart';
import 'package:sinavist/features/planner/data/study_planner_notifier.dart';
import 'package:sinavist/features/planner/presentation/study_task_launcher.dart';
import 'package:sinavist/features/profile/data/user_preferences_notifier.dart';
import 'package:sinavist/features/profile/presentation/paywall_screen.dart';
import 'package:sinavist/features/quiz/data/models/question.dart';
import 'package:sinavist/features/quiz/presentation/quiz_screen.dart';
import 'package:sinavist/shared/widgets/empty_state_view.dart';
import 'package:sinavist/shared/widgets/kadro_filter_chips.dart';
import 'package:sinavist/shared/widgets/responsive_grid.dart';
import 'package:sinavist/shared/widgets/tactile_card.dart';
import 'package:sinavist/shared/widgets/tugrul_avatar.dart';
import 'package:sinavist/shared/widgets/math_text.dart';
import 'package:sinavist/shared/widgets/question_figure.dart';
import 'package:sinavist/features/tour/data/tour_progress.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

/// Yanlış yapılan soruların biriktiği ve tekrar çözülebildiği Yanlış Defteri ekranı.
class MistakesScreen extends ConsumerStatefulWidget {
  final MistakeRepository mistakeRepository;
  final VoidCallback? onCompleted;
  final String? taskId;

  const MistakesScreen({
    super.key,
    this.mistakeRepository = const MistakeRepository(),
    this.onCompleted,
    this.taskId,
  });

  @override
  ConsumerState<MistakesScreen> createState() => _MistakesScreenState();
}

class _MistakesScreenState extends ConsumerState<MistakesScreen> {
  String _selectedLesson = 'Tümü';
  bool _hasNotifiedCompletion = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        ref
            .read(tourProgressProvider.notifier)
            .markStarterTask(StarterTaskIds.mistakes);
      } catch (_) {
        // ProviderScope olmayan izole ekran testleri.
      }
    });
    if (widget.onCompleted != null &&
        widget.mistakeRepository.getMistakes().isEmpty) {
      _hasNotifiedCompletion = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        widget.onCompleted?.call();
      });
    }
  }

  void _notifyDone() {
    if (!_hasNotifiedCompletion) {
      _hasNotifiedCompletion = true;
      widget.onCompleted?.call();
    }
  }

  Future<void> _solveMistakes(List<Question> mistakes) async {
    if (mistakes.isEmpty) return;

    bool isPro = false;
    try {
      isPro = ref.read(userPreferencesProvider).isPro;
    } catch (_) {
      // ProviderScope bulunmayan izole test fallback
    }

    if (!isPro) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Sınavist PRO ile yanlış yaptığınız sorulardan dilediğiniz an özel testler üretebilirsiniz.',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
      await Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute(
          builder: (_) => const PaywallScreen(
            reasonMessage: 'Akıllı Yanlış Defteri Test Üretici: Yanlış yaptığınız sorulardan özel testler üretip çözmek Sınavist PRO üyelerine özeldir.',
          ),
        ),
      );
      if (mounted) setState(() {});
      return;
    }

    await Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(
        builder: (_) => QuizScreen(
          questions: mistakes,
          mistakeRepository: widget.mistakeRepository,
          customTitle: _selectedLesson == 'Tümü'
              ? 'Yanlış Defteri Testi'
              : '$_selectedLesson Yanlışları Testi',
          quizKind: 'mistake_review',
          onCompleted: _notifyDone,
          taskId: widget.taskId,
        ),
      ),
    );

    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _exportMistakesPdf(
    List<Question> mistakes,
    String lessonName,
    String examScopeLabel,
    bool isPro,
  ) async {
    final title = lessonName == 'Tümü'
        ? 'Yanlış Defteri Tekrar Testi'
        : '$lessonName Yanlış Defteri';
    await TestPdfExportSheet.openOrShowPaywall(
      context: context,
      isPro: isPro,
      questions: mistakes,
      title: title,
      examScopeLabel: examScopeLabel,
      paywallReasonMessage: 'Yanlışlarınızdan yazdırılabilir A4 kitapçık ve optik form PDF üretmek Sınavist PRO üyelerine özeldir.',
    );
  }

  Future<void> _startDueReview(List<Question> dueQuestions) async {
    if (dueQuestions.isEmpty) return;

    await Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(
        builder: (_) => QuizScreen(
          questions: dueQuestions,
          mistakeRepository: widget.mistakeRepository,
          customTitle: 'Günlük Leitner Tekrarı (${dueQuestions.length} Soru)',
          quizKind: 'mistake_review',
          onCompleted: _notifyDone,
          taskId: widget.taskId,
        ),
      ),
    );

    if (mounted) {
      setState(() {});
    }
  }

  void _removeMistake(String questionId) {
    setState(() {
      widget.mistakeRepository.removeMistake(questionId);
    });
    if (widget.mistakeRepository.getMistakes().isEmpty) {
      _notifyDone();
    }
  }

  void _goToHome() {
    popBranchToRoot();

    final rootNav = Navigator.maybeOf(context, rootNavigator: true);
    final branchNav = Navigator.maybeOf(context);

    if (branchNav != null && branchNav != rootNav && branchNav.canPop()) {
      branchNav.popUntil((route) => route.isFirst);
    }

    if (rootNav != null && rootNav.canPop()) {
      rootNav.popUntil((route) => route.isFirst);
    }

    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.go('/');
    }
  }

  StudyTask? _resolveNextDailyTask() {
    if (widget.taskId == null && widget.onCompleted == null) return null;
    try {
      final planner = ref.watch(studyPlannerProvider);
      return planner.tasks
          .where((t) => !t.isCompleted && t.id != widget.taskId)
          .firstOrNull;
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final entries = widget.mistakeRepository.getReviewEntries();
    final nextTask = _resolveNextDailyTask();
    final isDailyFlow = widget.taskId != null || widget.onCompleted != null;

    if (entries.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Yanlış Defteri & Çeldirici Analizi')),
        body: _EmptyMistakesView(
          onGoHome: _goToHome,
          nextTask: isDailyFlow ? nextTask : null,
          onNextTask: (isDailyFlow && nextTask != null)
              ? () {
                  final nav = Navigator.maybeOf(context);
                  if (nav != null && nav.canPop()) {
                    nav.pop();
                  }
                  StudyTaskLauncher.launch(context, ref, nextTask);
                }
              : null,
        ),
      );
    }

    final lessonCounts = <String, int>{};
    for (final entry in entries) {
      final lesson = entry.question.lesson;
      lessonCounts[lesson] = (lessonCounts[lesson] ?? 0) + 1;
    }

    final curriculum = readOrWatchCurriculum(ref);
    final filterLessons = curriculum.buildFilterLessons(
      entries.map((e) => e.question.lesson),
    );
    final effectiveSelected = filterLessons.contains(_selectedLesson)
        ? _selectedLesson
        : 'Tümü';

    final filteredEntries = effectiveSelected == 'Tümü'
        ? entries
        : entries.where((e) => e.question.lesson == effectiveSelected).toList();
    final filteredQuestions = filteredEntries
        .map((e) => e.question)
        .toList(growable: false);
    final dueEntries = widget.mistakeRepository.getDueEntries();
    final dueQuestions = dueEntries
        .map((e) => e.question)
        .toList(growable: false);

    bool isPro = false;
    try {
      isPro = ref.watch(userPreferencesProvider).isPro;
    } catch (_) {
      // ProviderScope bulunmayan izole test fallback
    }

    final filterOptions = filterLessons
        .map(
          (lessonName) => KadroFilterOption<String>(
            value: lessonName,
            label: lessonName == 'Tümü'
                ? 'Tümü (${entries.length})'
                : '$lessonName (${lessonCounts[lessonName] ?? 0})',
          ),
        )
        .toList(growable: false);

    final isSplitPane = ResponsiveBreakpoints.usesSplitPane(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Yanlış Defteri & Çeldirici Analizi')),
      body: ResponsiveContentWrapper(
        maxWidth: isSplitPane ? 1200 : 720,
        padding: EdgeInsets.zero,
        child: Padding(
          padding: AppSpacing.pagePadding(context),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              KadroFilterChips<String>(
                options: filterOptions,
                selectedValue: effectiveSelected,
                wrap: isSplitPane,
                onSelected: (selectedLesson) {
                  setState(() {
                    _selectedLesson = selectedLesson;
                  });
                },
              ),
              AppSpacing.gapSm,

              Expanded(
                child: Scrollbar(
                  child: CustomScrollView(
                    slivers: [
                      SliverToBoxAdapter(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (dueQuestions.isNotEmpty) ...[
                              _LeitnerDueReviewBanner(
                                dueCount: dueQuestions.length,
                                onStartReview: () =>
                                    _startDueReview(dueQuestions),
                              ),
                              AppSpacing.gapSm,
                            ],
                            _MistakeHeaderCard(
                              mistakeCount: filteredQuestions.length,
                              lessonName: effectiveSelected,
                              totalMistakes: entries.length,
                              onSolveAll: () =>
                                  _solveMistakes(filteredQuestions),
                              onExportPdf: () => _exportMistakesPdf(
                                filteredQuestions,
                                effectiveSelected,
                                curriculum.title,
                                isPro,
                              ),
                              isPro: isPro,
                            ),
                            AppSpacing.gapMd,
                          ],
                        ),
                      ),
                      if (filteredEntries.isEmpty)
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 32),
                            child: Center(
                              child: Text(
                                '$effectiveSelected dersinden yanlışınız bulunmuyor.',
                                style: Theme.of(context).textTheme.bodyMedium
                                    ?.copyWith(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant,
                                    ),
                              ),
                            ),
                          ),
                        )
                      else if (filteredEntries.length <= 20)
                        SliverToBoxAdapter(
                          child: isSplitPane
                              ? ResponsiveGrid(
                                  columns: 2,
                                  spacing: 12,
                                  runSpacing: 12,
                                  children: [
                                    for (final entry in filteredEntries)
                                      _MistakeQuestionCard(
                                        entry: entry,
                                        margin: EdgeInsets.zero,
                                        onDelete: () =>
                                            _removeMistake(entry.question.id),
                                      ),
                                  ],
                                )
                              : Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    for (final entry in filteredEntries)
                                      _MistakeQuestionCard(
                                        entry: entry,
                                        onDelete: () =>
                                            _removeMistake(entry.question.id),
                                      ),
                                  ],
                                ),
                        )
                      else if (isSplitPane)
                        SliverList.builder(
                          itemCount: (filteredEntries.length + 1) ~/ 2,
                          itemBuilder: (context, rowIndex) {
                            final leftIdx = rowIndex * 2;
                            final rightIdx = leftIdx + 1;
                            final left = filteredEntries[leftIdx];
                            final right = rightIdx < filteredEntries.length
                                ? filteredEntries[rightIdx]
                                : null;
                            return Padding(
                              padding: EdgeInsets.only(
                                bottom:
                                    rowIndex + 1 <
                                        (filteredEntries.length + 1) ~/ 2
                                    ? 12
                                    : 0,
                              ),
                              child: IntrinsicHeight(
                                child: Row(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Expanded(
                                      child: _MistakeQuestionCard(
                                        entry: left,
                                        margin: EdgeInsets.zero,
                                        onDelete: () =>
                                            _removeMistake(left.question.id),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: right != null
                                          ? _MistakeQuestionCard(
                                              entry: right,
                                              margin: EdgeInsets.zero,
                                              onDelete: () => _removeMistake(
                                                right.question.id,
                                              ),
                                            )
                                          : const SizedBox.shrink(),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        )
                      else
                        SliverList.builder(
                          itemCount: filteredEntries.length,
                          itemBuilder: (context, index) {
                            final entry = filteredEntries[index];
                            return _MistakeQuestionCard(
                              entry: entry,
                              onDelete: () => _removeMistake(entry.question.id),
                            );
                          },
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyMistakesView extends StatelessWidget {
  final VoidCallback onGoHome;
  final StudyTask? nextTask;
  final VoidCallback? onNextTask;

  const _EmptyMistakesView({
    required this.onGoHome,
    this.nextTask,
    this.onNextTask,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const EmptyStateView(
          mascotMood: TugrulMood.detective,
          icon: PhosphorIconsRegular.checkCircle,
          title: 'Yanlış defterinde bekleyen soru yok',
          description: 'Testlerde yanlış yaptığınız sorular otomatik olarak burada birikir.',
        ),
        if (nextTask != null && onNextTask != null) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
            child: FilledButton.icon(
              onPressed: onNextTask,
              style: FilledButton.styleFrom(
                backgroundColor: colorScheme.secondary,
                foregroundColor: colorScheme.onSecondary,
              ),
              icon: const PhosphorIcon(PhosphorIconsBold.arrowRight, size: 16),
              label: Text(
                'Sıradaki Göreve Geç: ${nextTask!.title} →',
                softWrap: true,
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ],
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 12,
          runSpacing: 10,
          children: [
            FilledButton.tonalIcon(
              onPressed: () {
                Navigator.of(context, rootNavigator: true).pushReplacement(
                  MaterialPageRoute(builder: (_) => const QuizScreen()),
                );
              },
              icon: const PhosphorIcon(PhosphorIconsBold.play, size: 16),
              label: const Text('Yeni Test Çöz'),
            ),
            OutlinedButton.icon(
              onPressed: () {
                Navigator.of(context, rootNavigator: true).pushReplacement(
                  MaterialPageRoute(builder: (_) => const FlashcardsScreen()),
                );
              },
              icon: const PhosphorIcon(PhosphorIconsRegular.cards, size: 16),
              label: const Text('Bilgi Kartlarına Git'),
            ),
            OutlinedButton.icon(
              onPressed: onGoHome,
              icon: const PhosphorIcon(PhosphorIconsRegular.house, size: 16),
              label: const Text('Ana Sayfaya Dön'),
            ),
          ],
        ),
      ],
    );
  }
}

class _LeitnerDueReviewBanner extends StatelessWidget {
  final int dueCount;
  final VoidCallback onStartReview;

  const _LeitnerDueReviewBanner({
    required this.dueCount,
    required this.onStartReview,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isWide = ResponsiveBreakpoints.usesSplitPane(context);

    final infoRow = Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: colorScheme.tertiaryContainer,
            borderRadius: BorderRadius.circular(10),
          ),
          child: PhosphorIcon(
            PhosphorIconsFill.repeat,
            size: 18,
            color: colorScheme.onTertiaryContainer,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Bugün Tekrar Etmeniz Gereken $dueCount Soru',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: colorScheme.onSurface,
                ),
              ),
              Text(
                'Leitner 1·3·7·14 gün kutularından vadesi gelenler hazır.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );

    final actionButton = FilledButton.tonalIcon(
      key: const ValueKey('mistakes_start_due_review_button'),
      onPressed: onStartReview,
      icon: const PhosphorIcon(PhosphorIconsBold.clockClockwise, size: 16),
      label: const Text('Günlük Tekrarı Başlat'),
    );

    return TactileCard(
      backgroundColor: Color.alphaBlend(
        colorScheme.tertiaryContainer.withAlpha(110),
        colorScheme.surface,
      ),
      borderColor: colorScheme.tertiary,
      lipColor: colorScheme.tertiary,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: isWide
          ? Row(
              children: [
                Expanded(child: infoRow),
                const SizedBox(width: 12),
                actionButton,
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [infoRow, const SizedBox(height: 10), actionButton],
            ),
    );
  }
}

class _MistakeHeaderCard extends StatelessWidget {
  final int mistakeCount;
  final String lessonName;
  final int totalMistakes;
  final VoidCallback onSolveAll;
  final VoidCallback? onExportPdf;
  final bool isPro;

  const _MistakeHeaderCard({
    required this.mistakeCount,
    required this.onSolveAll,
    this.onExportPdf,
    this.lessonName = 'Tümü',
    this.totalMistakes = 0,
    this.isPro = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final titleText = lessonName == 'Tümü'
        ? '$mistakeCount Yanlış Soru'
        : '$lessonName: $mistakeCount Yanlış';

    final buttonText = isPro
        ? (lessonName == 'Tümü'
              ? 'Tüm Yanlışları Tekrar Çöz'
              : '$lessonName Yanlışlarınızı Çözün ($mistakeCount)')
        : (lessonName == 'Tümü'
              ? 'Yanlışlarımdan Özel Test Üret (PRO)'
              : '$lessonName Yanlışlarınızdan Test Üretin (PRO)');

    final subtitleText = isPro
        ? 'Tekrar çözerek doğrulayın, defterden otomatik çıksın.'
        : 'Sınavist PRO: Yanlışlarınızdan tek tıkla özel tekrar testleri üretin.';

    return TactileCard(
      backgroundColor: Color.alphaBlend(
        colorScheme.errorContainer.withAlpha(110),
        colorScheme.surface,
      ),
      borderColor: colorScheme.error,
      lipColor: colorScheme.error,
      child: Column(
        children: [
          Row(
            children: [
              TugrulAvatar(
                mood: TugrulMood.detective,
                size: 56,
                ringColor: colorScheme.error,
                onTap: () =>
                    TugrulTipsSheet.show(context, mood: TugrulMood.detective),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      titleText,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: colorScheme.onSurface,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitleText,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: mistakeCount > 0 ? onSolveAll : null,
              icon: PhosphorIcon(
                isPro ? PhosphorIconsBold.play : PhosphorIconsFill.crown,
                size: 16,
              ),
              label: Text(buttonText),
            ),
          ),
          if (onExportPdf != null) ...[
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                key: const ValueKey('mistakes_export_pdf_button'),
                onPressed: mistakeCount > 0 ? onExportPdf : null,
                icon: PhosphorIcon(
                  isPro
                      ? PhosphorIconsRegular.filePdf
                      : PhosphorIconsFill.crown,
                  size: 16,
                ),
                label: const Text('Yanlışlarımdan A4 PDF Üret'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _MistakeQuestionCard extends StatelessWidget {
  final MistakeReviewEntry entry;
  final VoidCallback onDelete;
  final EdgeInsetsGeometry margin;

  const _MistakeQuestionCard({
    required this.entry,
    required this.onDelete,
    this.margin = const EdgeInsets.only(bottom: 12),
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final question = entry.question;
    final isDueNow = entry.isDue();

    return Padding(
      padding: margin,
      child: TactileCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      KadroBadge(
                        label: '${question.lesson} · ${question.topic}',
                        tone: KadroBadgeTone.secondary,
                      ),
                      KadroBadge(
                        label:
                            '${LeitnerScheduler.boxBadgeLabel(entry.reviewBox)} · ${LeitnerScheduler.formatRemainingReviewLabel(entry.nextReviewAt)}',
                        backgroundColor: isDueNow
                            ? colorScheme.tertiaryContainer
                            : colorScheme.primaryContainer.withAlpha(110),
                        foregroundColor: isDueNow
                            ? colorScheme.onTertiaryContainer
                            : colorScheme.onSurface,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const PhosphorIcon(
                    PhosphorIconsRegular.trash,
                    size: 18,
                  ),
                  color: colorScheme.error,
                  tooltip: 'Defterden Sil',
                  onPressed: onDelete,
                ),
              ],
            ),
            const SizedBox(height: 8),

            MathText(
              question.text,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w500,
              ),
            ),
            if (question.figureSvg != null) ...[
              const SizedBox(height: 10),
              QuestionFigure(svg: question.figureSvg!, maxScale: 1),
            ],
            const SizedBox(height: 12),

            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: colorScheme.outlineVariant),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: PhosphorIcon(
                          PhosphorIconsFill.checkCircle,
                          color: colorScheme.secondary,
                          size: 16,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: MathText(
                          'Doğru Cevap: ${question.options[question.correctIndex]}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurface,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (question.explanation.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    MathText(
                      question.explanation,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  if (question.distractorTrap != null &&
                      question.distractorTrap!.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: colorScheme.tertiaryContainer,
                        borderRadius: BorderRadius.circular(6),
                        border: Border(
                          left: BorderSide(
                            color: colorScheme.tertiary,
                            width: 3,
                          ),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              PhosphorIcon(
                                PhosphorIconsBold.warningCircle,
                                color: colorScheme.onTertiaryContainer,
                                size: 14,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                'ÖSYM Çeldirici Tuzağı:',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: colorScheme.onTertiaryContainer,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          MathText(
                            question.distractorTrap!,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onTertiaryContainer,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
