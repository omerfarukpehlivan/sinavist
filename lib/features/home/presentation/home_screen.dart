import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sinavist/shared/widgets/kadro_badge.dart';
import 'package:sinavist/core/config/app_config_service.dart';
import 'package:sinavist/core/config/app_remote_config.dart';
import 'package:sinavist/core/theme/app_spacing.dart';
import 'package:sinavist/core/utils/exam_calendar_utils.dart';
import 'package:sinavist/core/utils/leitner_queue_summary.dart';
import 'package:sinavist/core/utils/responsive_layout.dart';
import 'package:sinavist/features/auth/data/auth_notifier.dart';
import 'package:sinavist/features/flashcards/presentation/flashcards_screen.dart';
import 'package:sinavist/features/home/data/home_greeting.dart';
import 'package:sinavist/features/lessons/data/curriculum_registry.dart';
import 'package:sinavist/features/mistakes/presentation/mistakes_screen.dart';
import 'package:sinavist/features/planner/data/study_planner_notifier.dart';
import 'package:sinavist/features/planner/presentation/widgets/home_daily_plan_card.dart';
import 'package:sinavist/features/profile/data/user_preferences_notifier.dart';
import 'package:sinavist/features/quiz/presentation/quiz_screen.dart';
import 'package:sinavist/features/stats/data/study_stats_notifier.dart';
import 'package:sinavist/features/tour/presentation/starter_checklist_card.dart';
import 'package:sinavist/features/tour/presentation/welcome_tour_gate.dart';
import 'package:sinavist/shared/widgets/section_title.dart';
import 'package:sinavist/shared/widgets/tactile_card.dart';
import 'package:sinavist/shared/widgets/target_exam_selector_bottom_sheet.dart';
import 'package:sinavist/shared/widgets/tugrul_avatar.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

/// Ana sayfa: saate göre selamlayan Tuğrul sahnesi, kompakt sınav geri sayımı,
/// günün çalışma görevleri, ardından tekrar kuyruğu ve hatırlatıcılar.
///
/// Sıralama kuralı: görevler önceliklidir; geri sayım tek satırlık kısa bir
/// bilgi şeridi olarak hemen üstlerinde durur.
///
/// Web/Angular benzetmesi: KPSS adayının günlük ilerlemesini ve araçlarını yöneten `HomeDashboardComponent`.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return WelcomeTourGate(child: _buildContent(context, ref));
  }

  Widget _buildContent(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);
    final greeting = HomeGreeting.build(
      time: DateTime.now(),
      displayName: auth.isAuthenticated ? auth.displayName : null,
    );
    final stats = ref.watch(studyStatsProvider);
    final plannerState = ref.watch(studyPlannerProvider);
    final pendingCount = plannerState.remainingCount;
    final remaining = (stats.dailyGoal - stats.dailySolvedCount).clamp(
      0,
      stats.dailyGoal,
    );
    final isGoalMet =
        stats.dailySolvedCount >= stats.dailyGoal && stats.dailyGoal > 0;
    final showTabletBento = ResponsiveBreakpoints.isWideTablet(context);
    final showPortraitTabletColumns =
        !showTabletBento && MediaQuery.sizeOf(context).width >= 720;
    final activeSelection = readOrWatchExamSelection(ref);
    final leitnerSummary = LeitnerQueueSummary.compute(
      selection: activeSelection,
    );

    if (showTabletBento) {
      return ResponsivePageFrame(
        showScrollbar: true,
        child: SingleChildScrollView(
          padding: AppSpacing.pagePadding(context),
          child: _DesktopHomeBentoLayout(
            greeting: greeting,
            solved: stats.dailySolvedCount,
            goal: stats.dailyGoal,
            streakDays: stats.streakDays,
            isGoalMet: isGoalMet,
            remaining: remaining,
            pendingCount: pendingCount,
            weakestLesson: stats.weakestLesson,
            leitnerSummary: leitnerSummary,
          ),
        ),
      );
    }

    final hasWeakLesson =
        stats.weakestLesson.isNotEmpty &&
        stats.weakestLesson != 'Henüz veri yok';

    if (showPortraitTabletColumns) {
      return ResponsivePageFrame(
        showScrollbar: true,
        child: ListView(
          padding: AppSpacing.pagePadding(context),
          children: [
            _HomeHeroStage(
              greeting: greeting,
              solved: stats.dailySolvedCount,
              goal: stats.dailyGoal,
              streakDays: stats.streakDays,
              isGoalMet: isGoalMet,
              remaining: remaining,
            ),
            AppSpacing.gapMd,
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 6,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const HomeDailyPlanCard(),
                      const StarterChecklistCard(
                        margin: EdgeInsets.only(top: 16),
                      ),
                      if (leitnerSummary.hasDueItems) ...[
                        AppSpacing.gapMd,
                        _LeitnerQueueHomeBanner(summary: leitnerSummary),
                      ],
                      if (hasWeakLesson) ...[
                        AppSpacing.gapMd,
                        _WeakLessonHomeBanner(
                          weakestLesson: stats.weakestLesson,
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  flex: 5,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const _ExamCountdownBanner(),
                      AppSpacing.gapMd,
                      const SectionTitle('Hatırlatıcılar'),
                      _SmartRemindersCard(
                        pendingCount: pendingCount,
                        remainingQuestions: remaining,
                        streakDays: stats.streakDays,
                        isGoalMet: isGoalMet,
                        weakestLesson: stats.weakestLesson,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    return ResponsivePageFrame(
      child: ListView(
        padding: AppSpacing.pagePadding(context),
        children: [
          // 1. Saate göre selam + Tuğrul & Günlük Hedef Sahnesi
          _HomeHeroStage(
            greeting: greeting,
            solved: stats.dailySolvedCount,
            goal: stats.dailyGoal,
            streakDays: stats.streakDays,
            isGoalMet: isGoalMet,
            remaining: remaining,
          ),
          AppSpacing.gapMd,

          // 2. Sınava kalan süre (tek satırlık kompakt şerit)
          const _ExamCountdownBanner(),
          AppSpacing.gapMd,

          // 3. Bugünün Çalışma Planı (öncelikli içerik: görevler)
          const HomeDailyPlanCard(),
          AppSpacing.gapMd,

          // 3b. Yeni adaylar için "Sınavist'i Keşfedin" görevleri
          const StarterChecklistCard(),

          // 4. Leitner Akıllı Aralıklı Tekrar Kuyruğu
          if (leitnerSummary.hasDueItems) ...[
            _LeitnerQueueHomeBanner(summary: leitnerSummary),
            AppSpacing.gapMd,
          ],

          // 5. Zayıf Konu Önerisi (yanlış verisi oluştuğunda öne çıkar)
          if (hasWeakLesson) ...[
            _WeakLessonHomeBanner(weakestLesson: stats.weakestLesson),
            AppSpacing.gapMd,
          ],

          // 6. Hatırlatıcılar
          const SectionTitle('Hatırlatıcılar'),
          _SmartRemindersCard(
            pendingCount: pendingCount,
            remainingQuestions: remaining,
            streakDays: stats.streakDays,
            isGoalMet: isGoalMet,
            weakestLesson: stats.weakestLesson,
          ),
        ],
      ),
    );
  }
}

/// Web/Masaüstü (`>= 1024px`) için 12 kolon mantığında 2 sütunlu Bento kokpit düzeni.
///
/// Sol ana akış (`flex: 7`) selamlı Tuğrul hedef kartını, hemen altında günün
/// görevlerini, ardından tekrar kuyruğu ve zayıf ders radarını; sağ aksiyon
/// sütunu (`flex: 5`) ise kompakt sınav geri sayımı ile akıllı hatırlatıcıları sergiler.
class _DesktopHomeBentoLayout extends StatelessWidget {
  final String greeting;
  final int solved;
  final int goal;
  final int streakDays;
  final bool isGoalMet;
  final int remaining;
  final int pendingCount;
  final String weakestLesson;
  final LeitnerQueueSummary leitnerSummary;

  const _DesktopHomeBentoLayout({
    required this.greeting,
    required this.solved,
    required this.goal,
    required this.streakDays,
    required this.isGoalMet,
    required this.remaining,
    required this.pendingCount,
    required this.weakestLesson,
    required this.leitnerSummary,
  });

  @override
  Widget build(BuildContext context) {
    final hasWeakLesson =
        weakestLesson.isNotEmpty && weakestLesson != 'Henüz veri yok';

    final isLargeTablet = ResponsiveBreakpoints.isLargeTablet(context);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: isLargeTablet ? 7 : 6,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _HomeHeroStage(
                greeting: greeting,
                solved: solved,
                goal: goal,
                streakDays: streakDays,
                isGoalMet: isGoalMet,
                remaining: remaining,
              ),
              AppSpacing.gapMd,
              const HomeDailyPlanCard(),
              const StarterChecklistCard(margin: EdgeInsets.only(top: 16)),
              if (leitnerSummary.hasDueItems) ...[
                AppSpacing.gapMd,
                _LeitnerQueueHomeBanner(summary: leitnerSummary),
              ],
              if (hasWeakLesson) ...[
                AppSpacing.gapMd,
                _WeakLessonHomeBanner(weakestLesson: weakestLesson),
              ],
            ],
          ),
        ),
        SizedBox(width: isLargeTablet ? 20 : 16),
        Expanded(
          flex: 5,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _ExamCountdownBanner(),
              AppSpacing.gapMd,
              const SectionTitle('Hatırlatıcılar'),
              _SmartRemindersCard(
                pendingCount: pendingCount,
                remainingQuestions: remaining,
                streakDays: streakDays,
                isGoalMet: isGoalMet,
                weakestLesson: weakestLesson,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Tuğrul portresini günlük hedef çubuğu ve seri durumuyla tek sahnede buluşturan hero kartı.
///
/// Başlık, saate ve kullanıcının adına göre değişen selamdır ([HomeGreeting]);
/// hedefin tamamlandığı bilgisi alt satırda verilir.
class _HomeHeroStage extends StatelessWidget {
  final String greeting;
  final int solved;
  final int goal;
  final int streakDays;
  final bool isGoalMet;
  final int remaining;

  const _HomeHeroStage({
    required this.greeting,
    required this.solved,
    required this.goal,
    required this.streakDays,
    required this.isGoalMet,
    required this.remaining,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final textTheme = theme.textTheme;

    final progress = goal == 0 ? 0.0 : (solved / goal).clamp(0.0, 1.0);
    final percent = (progress * 100).round();
    final mood = isGoalMet ? TugrulMood.victory : TugrulMood.coach;

    return TactileCard(
      backgroundColor: colorScheme.surface,
      borderColor: isGoalMet
          ? colorScheme.secondary.withAlpha(120)
          : colorScheme.outlineVariant,
      lipColor: isGoalMet
          ? colorScheme.secondary.withAlpha(150)
          : colorScheme.outlineVariant.withAlpha(180),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    KadroBadge(
                      label: '$streakDays Gün Seri',
                      icon: PhosphorIconsFill.flame,
                      iconColor: colorScheme.tertiary,
                      backgroundColor: colorScheme.surfaceContainerLow,
                      foregroundColor: colorScheme.onSurface,
                      borderColor: colorScheme.outlineVariant,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      greeting,
                      key: const ValueKey('home_greeting'),
                      style: textTheme.titleLarge?.copyWith(
                        color: colorScheme.onSurface,
                        fontWeight: FontWeight.w700,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      solved == 0
                          ? 'Günün ilk testiyle KPSS ritmini yakalayın.'
                          : isGoalMet
                          ? '$solved soruyla bugünkü hedefi tamamladınız.'
                          : 'Bugün $solved soru çözdünüz, hedefe $remaining soru kaldı.',
                      style: textTheme.bodyMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              TugrulAvatar(
                mood: mood,
                size: ResponsiveBreakpoints.isLargeTablet(context) ? 88 : 70,
                ringColor: isGoalMet
                    ? colorScheme.secondary
                    : colorScheme.primary,
                tooltip: 'Çalışma Özeti',
                onTap: () => TugrulTipsSheet.show(context, mood: mood),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Sakin, yüksek kontrastlı ve nötr hedef kapsülü
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: colorScheme.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Bugünkü hedefiniz',
                            style: textTheme.labelSmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '$solved / $goal soru',
                            style: textTheme.titleLarge?.copyWith(
                              color: colorScheme.onSurface,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '%$percent',
                        style: textTheme.labelLarge?.copyWith(
                          color: isGoalMet
                              ? colorScheme.secondary
                              : colorScheme.primary,
                          fontWeight: FontWeight.w700,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    minHeight: 8,
                    value: progress,
                    backgroundColor: colorScheme.surfaceContainerHighest,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      isGoalMet ? colorScheme.secondary : colorScheme.primary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SmartRemindersCard extends StatelessWidget {
  final int pendingCount;
  final int remainingQuestions;
  final int streakDays;
  final bool isGoalMet;
  final String weakestLesson;

  const _SmartRemindersCard({
    required this.pendingCount,
    required this.remainingQuestions,
    required this.streakDays,
    required this.isGoalMet,
    required this.weakestLesson,
  });

  @override
  Widget build(BuildContext context) {
    return TactileCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      child: Column(
        children: [
          _ReminderItem(
            icon: PhosphorIconsRegular.clipboardText,
            title: 'Çalışma Planı',
            message: pendingCount > 0
                ? 'Bugün tamamlanmayı bekleyen $pendingCount çalışma göreviniz var'
                : 'Bugünkü çalışma planı görevlerinin tamamı bitti',
            onTap: () {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    pendingCount > 0
                        ? 'Bugün tamamlanmayı bekleyen $pendingCount göreviniz var, yukarıdaki çalışma planından hemen başlayabilirsiniz.'
                        : 'Bugünkü çalışma planı görevlerinin tamamını bitirdiniz!',
                  ),
                  duration: const Duration(seconds: 2),
                ),
              );
            },
          ),
          const Divider(height: 1),
          _ReminderItem(
            icon: PhosphorIconsRegular.flame,
            title: 'Seri & Hedef',
            message: !isGoalMet
                ? '$streakDays günlük serinizi korumak için kalan: $remainingQuestions soru'
                : 'Günlük soru hedefinizi tamamladınız, seriniz güvende',
            onTap: () {
              final dynamicLimit = remainingQuestions > 0
                  ? remainingQuestions.clamp(5, 20)
                  : 10;
              final targetLesson =
                  (weakestLesson.isNotEmpty &&
                      weakestLesson != 'Henüz veri yok')
                  ? weakestLesson
                  : null;
              Navigator.of(context, rootNavigator: true).push(
                MaterialPageRoute(
                  builder: (_) => QuizScreen(
                    fetchAllFromPool: true,
                    lessonFilter: targetLesson,
                    limit: dynamicLimit,
                    customTitle: 'Günlük Seri & Hedef Testi',
                  ),
                ),
              );
            },
          ),
          const Divider(height: 1),
          _ReminderItem(
            icon: PhosphorIconsRegular.bookmarks,
            title: 'Hızlı Pratik',
            message:
                'Yanlış defteri ve tekrar modlarıyla eksiklerinizi kapatın',
            onTap: () {
              Navigator.of(
                context,
                rootNavigator: true,
              ).push(MaterialPageRoute(builder: (_) => const MistakesScreen()));
            },
          ),
        ],
      ),
    );
  }
}

class _ReminderItem extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final VoidCallback onTap;

  const _ReminderItem({
    required this.icon,
    required this.title,
    required this.message,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final isCompact = ResponsiveBreakpoints.isCompact(context);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 2),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: colorScheme.outlineVariant),
              ),
              child: PhosphorIcon(
                icon,
                size: 18,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            SizedBox(width: isCompact ? 10 : 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: textTheme.titleSmall?.copyWith(
                      color: colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    message,
                    style: textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            PhosphorIcon(
              PhosphorIconsRegular.caretRight,
              size: 16,
              color: colorScheme.outline,
            ),
          ],
        ),
      ),
    );
  }
}

/// Ana sayfada bugünkü Leitner (`1·3·7·14 gün`) tekrar kuyruğunu gösterir (`TASK-158`).
class _LeitnerQueueHomeBanner extends StatelessWidget {
  final LeitnerQueueSummary summary;

  const _LeitnerQueueHomeBanner({required this.summary});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return TactileCard(
      backgroundColor: Color.alphaBlend(
        colorScheme.tertiaryContainer.withAlpha(90),
        colorScheme.surface,
      ),
      borderColor: colorScheme.tertiary,
      lipColor: colorScheme.tertiary,
      padding: const EdgeInsets.all(14),
      onTap: () {
        if (summary.dueMistakesCount > 0) {
          Navigator.of(
            context,
            rootNavigator: true,
          ).push(MaterialPageRoute(builder: (_) => const MistakesScreen()));
        } else {
          Navigator.of(context, rootNavigator: true).push(
            MaterialPageRoute(
              builder: (_) => const FlashcardsScreen(startInDueMode: true),
            ),
          );
        }
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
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
                  children: [
                    Text(
                      'Bugün Tekrar Etmeniz Gereken ${summary.totalDueCount} Öğe',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: colorScheme.onSurface,
                      ),
                    ),
                    Text(
                      '${summary.dueMistakesCount} Yanlış Soru · ${summary.dueFlashcardsCount} Bilgi Kartı vadesi geldi',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (summary.dueMistakesCount > 0)
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.of(context, rootNavigator: true).push(
                      MaterialPageRoute(builder: (_) => const MistakesScreen()),
                    );
                  },
                  icon: const PhosphorIcon(
                    PhosphorIconsRegular.bookmarks,
                    size: 15,
                  ),
                  label: Text('Sorular (${summary.dueMistakesCount})'),
                ),
              if (summary.dueFlashcardsCount > 0)
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.of(context, rootNavigator: true).push(
                      MaterialPageRoute(
                        builder: (_) =>
                            const FlashcardsScreen(startInDueMode: true),
                      ),
                    );
                  },
                  icon: const PhosphorIcon(
                    PhosphorIconsRegular.cards,
                    size: 15,
                  ),
                  label: Text('Kartlar (${summary.dueFlashcardsCount})'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Ana sayfada en zayıf derse özel 10 soruluk güçlendirme önerisi.
class _WeakLessonHomeBanner extends StatelessWidget {
  final String weakestLesson;

  const _WeakLessonHomeBanner({required this.weakestLesson});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return TactileCard(
      backgroundColor: colorScheme.surface,
      borderColor: colorScheme.outlineVariant,
      lipColor: colorScheme.outlineVariant.withAlpha(180),
      padding: const EdgeInsets.all(14),
      onTap: () {
        Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute(
            builder: (_) => QuizScreen(
              lessonFilter: weakestLesson,
              customTitle: '$weakestLesson — Zayıf Konuyu Güçlendir',
              limit: 10,
            ),
          ),
        );
      },
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: colorScheme.outlineVariant),
            ),
            alignment: Alignment.center,
            child: PhosphorIcon(
              PhosphorIconsRegular.trendDown,
              size: 20,
              color: colorScheme.tertiary,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Zayıf Konuyu Güçlendir · 10 Soru',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '$weakestLesson dersindeki eksiklerinizi kapatmak için kısa test başlatın.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          PhosphorIcon(
            PhosphorIconsRegular.caretRight,
            color: colorScheme.outline,
            size: 16,
          ),
        ],
      ),
    );
  }
}

/// Hedef sınava kalan süreyi tek satırda gösteren kompakt geri sayım şeridi.
///
/// Solda sınav adı ve tahmini ay/gün dökümü, sağda büyük gün sayısı durur;
/// kartın tamamına dokunmak hedef sınav seçicisini açar. Ana sayfada görevlerin
/// önüne geçmemesi için eski 3 kutulu (YIL/AY/GÜN) sayaç yerine bu şerit kullanılır.
///
/// Web/Angular benzetmesi: tıklanabilir bir `mat-list-item` gibi; tüm satır tek aksiyondur.
class _ExamCountdownBanner extends ConsumerWidget {
  const _ExamCountdownBanner();

  /// "9 ay 2 gün" veya "1 yıl 3 ay" gibi kısa, küçük harfli döküm.
  static String _breakdown(ExamRemainingDetails remaining) {
    final parts = <String>[
      if (remaining.years > 0) '${remaining.years} yıl',
      if (remaining.months > 0) '${remaining.months} ay',
      if (remaining.days > 0) '${remaining.days} gün',
    ];
    return parts.join(' ');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final textTheme = theme.textTheme;

    final prefs = ref.watch(userPreferencesProvider);
    final remoteConfig =
        ref.watch(appRemoteConfigProvider).asData?.value ??
        AppRemoteConfig.fallback;
    // Eski `targetExam` anahtarı sınav ailesini taşımaz; E-KPSS seçiliyken KPSS
    // gösterilmemesi için seçimin kendisi okunur (`TASK-203`).
    final selection = prefs.examSelection;
    final remaining = selection.detailedRemaining(config: remoteConfig);
    final hasArrived = remaining.hasArrived;
    final breakdown = _breakdown(remaining);

    return TactileCard(
      key: const ValueKey('home_exam_countdown_card'),
      onTap: () => TargetExamSelectorBottomSheet.show(context),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: colorScheme.outlineVariant),
            ),
            alignment: Alignment.center,
            child: PhosphorIcon(
              PhosphorIconsFill.calendarBlank,
              size: 18,
              color: colorScheme.primary,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  selection.displayTitle,
                  style: textTheme.titleSmall?.copyWith(
                    color: colorScheme.onSurface,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Tooltip(
                  message: KpssExamTarget.osymDisclaimer,
                  child: Text(
                    hasArrived || breakdown.isEmpty
                        ? 'Tahmini takvim'
                        : 'Tahmini takvim · $breakdown',
                    style: textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          if (hasArrived)
            Text(
              'Sınav günü',
              style: textTheme.titleSmall?.copyWith(
                color: colorScheme.primary,
                fontWeight: FontWeight.w700,
              ),
            )
          else
            Semantics(
              label: 'Sınava ${remaining.totalDays} gün kaldı',
              excludeSemantics: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${remaining.totalDays}',
                    key: const ValueKey('home_exam_countdown_days'),
                    style: textTheme.titleLarge?.copyWith(
                      color: colorScheme.primary,
                      fontWeight: FontWeight.w700,
                      height: 1.1,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  Text(
                    'gün kaldı',
                    style: textTheme.labelSmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(width: 4),
          PhosphorIcon(
            PhosphorIconsRegular.caretRight,
            size: 16,
            color: colorScheme.onSurfaceVariant,
          ),
        ],
      ),
    );
  }
}
