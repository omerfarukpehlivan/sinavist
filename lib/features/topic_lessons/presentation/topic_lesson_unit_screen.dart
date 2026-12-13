import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sinavist/core/theme/app_spacing.dart';
import 'package:sinavist/core/utils/responsive_layout.dart';
import 'package:sinavist/features/exams/data/models/exam_selection.dart';
import 'package:sinavist/features/lessons/presentation/topic_tests_screen.dart';
import 'package:sinavist/features/profile/data/user_preferences_notifier.dart';
import 'package:sinavist/features/topic_lessons/data/models/topic_lesson_models.dart';
import 'package:sinavist/features/topic_lessons/data/topic_lesson_repository.dart';
import 'package:sinavist/features/topic_lessons/presentation/widgets/topic_lesson_block_widgets.dart';
import 'package:sinavist/shared/widgets/kadro_badge.dart';
import 'package:sinavist/shared/widgets/tactile_card.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:sinavist/shared/widgets/math_text.dart';

/// Tek bir konu anlatımı bölümünün (`TopicLessonUnit`) bloklarını sırayla
/// okunaklı kitapçık düzeninde (`maxWidth: 720`, `line-height >= 1.5`) çizen ekran (`TASK-168`).
///
/// Bölüm tamamlama kuralı:
/// - Kullanıcı en alttaki "Bölümü Bitir" butonuna bastığında bölüm tamamlanır.
/// - Tamamlandığında varsa "Sonraki Bölüm", son bölümdeyse
///   "Konu Testine Geç →" aksiyonu gösterilir.
class TopicLessonUnitScreen extends ConsumerStatefulWidget {
  final TopicLessonUnit unit;
  final List<TopicLessonUnit> allUnits;
  final ExamSelection? selection;
  final List<Object>? topicQuestionsOverride;

  const TopicLessonUnitScreen({
    super.key,
    required this.unit,
    this.allUnits = const [],
    this.selection,
    this.topicQuestionsOverride,
  });

  @override
  ConsumerState<TopicLessonUnitScreen> createState() =>
      _TopicLessonUnitScreenState();
}

class _TopicLessonUnitScreenState extends ConsumerState<TopicLessonUnitScreen> {
  final ScrollController _scrollController = ScrollController();

  TopicLessonUnit get unit => widget.unit;

  int get _currentUnitIndex {
    final idx = widget.allUnits.indexWhere((u) => u.id == unit.id);
    return idx >= 0 ? idx : 0;
  }

  TopicLessonUnit? get _nextUnit {
    if (widget.allUnits.isEmpty) return null;
    final idx = _currentUnitIndex;
    if (idx + 1 < widget.allUnits.length) {
      return widget.allUnits[idx + 1];
    }
    return null;
  }

  ExamSelection _effectiveSelection() {
    if (widget.selection != null) return widget.selection!;
    try {
      return ref.read(userPreferencesProvider).examSelection;
    } catch (_) {
      return ExamSelection.initial;
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _recordOpened();
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _recordOpened() {
    if (!mounted) return;
    try {
      final scopeKey = _effectiveSelection().scopeKey;
      ref
          .read(topicLessonProgressProvider.notifier)
          .recordOpened(unit.id, examScope: scopeKey);
    } catch (_) {}
  }

  Future<void> _handleCompleteUnit() async {
    final scopeKey = _effectiveSelection().scopeKey;
    ref
        .read(topicLessonProgressProvider.notifier)
        .markCompleted(unit.id, examScope: scopeKey);
  }

  void _openNextUnit(TopicLessonUnit next) {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => TopicLessonUnitScreen(
          unit: next,
          allUnits: widget.allUnits,
          selection: _effectiveSelection(),
          topicQuestionsOverride: widget.topicQuestionsOverride,
        ),
      ),
    );
  }

  void _openTopicTests() {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => TopicTestsScreen(
          lessonName: unit.lesson,
          topic: unit.topic,
          selection: _effectiveSelection(),
        ),
      ),
    );
  }

  Widget _buildBlockWidget(TopicLessonBlock block) {
    return switch (block) {
      TopicLessonHeadingBlock() => TopicLessonHeadingWidget(block: block),
      TopicLessonParagraphBlock() => TopicLessonParagraphWidget(block: block),
      TopicLessonBulletsBlock() => TopicLessonBulletsWidget(block: block),
      TopicLessonTableBlock() => TopicLessonTableWidget(block: block),
      TopicLessonTimelineBlock() => TopicLessonTimelineWidget(block: block),
      TopicLessonCalloutBlock() => TopicLessonCalloutWidget(block: block),
      TopicLessonKeyPointsBlock() => TopicLessonKeyPointsWidget(block: block),
      TopicLessonFigureBlock() => TopicLessonFigureWidget(block: block),
      TopicLessonCheckQuestionsBlock() => const SizedBox.shrink(),
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final progressMap = ref.watch(topicLessonProgressProvider);
    final isCompleted = progressMap[unit.id]?.isCompleted ?? false;
    final nextUnit = _nextUnit;
    final totalUnits = widget.allUnits.isNotEmpty ? widget.allUnits.length : 1;
    final visibleBlocks = unit.blocks
        .where((b) => b is! TopicLessonCheckQuestionsBlock)
        .toList();

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              unit.topic,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              'Bölüm ${unit.unitOrder} / $totalUnits · ~${unit.estimatedMinutes} dk okuma',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
      body: ResponsiveContentWrapper(
        maxWidth: 720,
        padding: EdgeInsets.zero,
        child: Scrollbar(
          controller: _scrollController,
          child: ListView(
            controller: _scrollController,
            padding: AppSpacing.pagePadding(context),
            children: [
              TactileCard(
                backgroundColor: colorScheme.surfaceContainerLow,
                borderColor: colorScheme.primary.withAlpha(110),
                lipColor: colorScheme.primary.withAlpha(140),
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        KadroBadge(
                          label: '${unit.lesson} · Bölüm ${unit.unitOrder}',
                          tone: KadroBadgeTone.primary,
                        ),
                        KadroBadge(
                          label: '${unit.estimatedMinutes} dk okuma',
                          icon: PhosphorIconsRegular.clock,
                          tone: KadroBadgeTone.neutral,
                        ),
                        if (isCompleted)
                          const KadroBadge(
                            label: 'Tamamlandı',
                            icon: PhosphorIconsFill.checkCircle,
                            tone: KadroBadgeTone.secondary,
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      unit.title,
                      style: theme.textTheme.titleLarge?.copyWith(
                        color: colorScheme.onSurface,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (unit.summary != null &&
                        unit.summary!.trim().isNotEmpty) ...[
                      const SizedBox(height: 6),
                      MathText(
                        unit.summary!,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                          height: 1.5,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),
              for (var i = 0; i < visibleBlocks.length; i++) ...[
                _buildBlockWidget(visibleBlocks[i]),
                if (i < visibleBlocks.length - 1) const SizedBox(height: 16),
              ],
              const SizedBox(height: 24),
              SafeArea(
                top: false,
                child: !isCompleted
                    ? FilledButton.icon(
                        key: const ValueKey('complete_unit_button'),
                        onPressed: _handleCompleteUnit,
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(double.infinity, 48),
                        ),
                        icon: const PhosphorIcon(
                          PhosphorIconsBold.checkCircle,
                          size: 18,
                        ),
                        label: const Text('Bölümü Bitir'),
                      )
                    : (nextUnit != null
                          ? FilledButton.icon(
                              key: const ValueKey('next_unit_button'),
                              onPressed: () => _openNextUnit(nextUnit),
                              style: FilledButton.styleFrom(
                                minimumSize: const Size(double.infinity, 48),
                              ),
                              icon: const PhosphorIcon(
                                PhosphorIconsBold.arrowRight,
                                size: 18,
                              ),
                              label: const Text('Sonraki Bölüm'),
                            )
                          : FilledButton.icon(
                              key: const ValueKey(
                                'go_to_topic_tests_from_unit_button',
                              ),
                              onPressed: _openTopicTests,
                              style: FilledButton.styleFrom(
                                backgroundColor: colorScheme.secondary,
                                foregroundColor: colorScheme.onSecondary,
                                minimumSize: const Size(double.infinity, 48),
                              ),
                              icon: const PhosphorIcon(
                                PhosphorIconsBold.arrowRight,
                                size: 18,
                              ),
                              label: const Text('Konu Testine Geç →'),
                            )),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }
}
