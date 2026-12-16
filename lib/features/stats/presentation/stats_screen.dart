import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sinavist/shared/widgets/kadro_badge.dart';
import 'package:sinavist/shared/widgets/kadro_filter_chips.dart';
import 'package:sinavist/core/theme/app_spacing.dart';
import 'package:sinavist/core/utils/responsive_layout.dart';
import 'package:sinavist/features/exams/data/models/exam_selection.dart';
import 'package:sinavist/features/lessons/data/curriculum_registry.dart';
import 'package:sinavist/features/lessons/data/models/exam_curriculum.dart';
import 'package:sinavist/features/quiz/presentation/quiz_screen.dart';
import 'package:sinavist/features/auth/data/auth_notifier.dart';
import 'package:sinavist/features/stats/data/cloud_sync_repository.dart';
import 'package:sinavist/features/stats/data/stats_analytics_calculator.dart';
import 'package:sinavist/features/profile/data/achievement_extras.dart';
import 'package:sinavist/features/profile/data/models/achievement_badge.dart';
import 'package:sinavist/features/stats/data/study_stats_notifier.dart';
import 'package:sinavist/features/stats/presentation/quiz_history_screen.dart';
import 'package:sinavist/features/stats/presentation/quiz_session_detail_screen.dart';
import 'package:sinavist/features/stats/presentation/widgets/league_journey_card.dart';
import 'package:sinavist/features/stats/presentation/widgets/stats_kpi_grid.dart';
import 'package:sinavist/features/stats/presentation/widgets/stats_lesson_comparison_card.dart';
import 'package:sinavist/features/stats/presentation/widgets/stats_trend_chart_card.dart';
import 'package:sinavist/features/stats/presentation/widgets/study_activity_heatmap_card.dart';
import 'package:sinavist/shared/widgets/kadro_error_state.dart';
import 'package:sinavist/shared/widgets/kadro_skeleton.dart';
import 'package:sinavist/shared/widgets/tactile_card.dart';
import 'package:sinavist/shared/widgets/tugrul_avatar.dart';
import 'package:sinavist/features/tour/presentation/tour_definitions.dart';
import 'package:sinavist/features/tour/presentation/tour_launcher.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

String _abbreviateLesson(String lessonName) {
  switch (lessonName) {
    case 'Tarih':
      return 'TAR';
    case 'Coğrafya':
      return 'COĞ';
    case 'Vatandaşlık':
      return 'VAT';
    case 'Güncel Bilgiler':
      return 'GÜN';
    case 'Türkçe':
      return 'TÜR';
    case 'Matematik':
    case 'Matematik & Geometri':
      return 'MAT';
    case 'Sözel Yetenek':
      return 'SÖZ';
    case 'Sayısal Yetenek':
      return 'SAY';
    case 'Mevzuat':
      return 'MEV';
    case 'Alan Hukuk':
      return 'HUK';
    case 'Alan İktisat':
      return 'İKT';
    case 'Alan Maliye':
      return 'MAL';
    case 'Alan Muhasebe':
      return 'MUH';
    case 'Alan İşletme':
      return 'İŞL';
    case 'Alan Kamu Yönetimi':
      return 'KYÖ';
    case 'Alan Uluslararası İlişkiler':
      return 'UİL';
    case 'Alan ÇEKO':
      return 'ÇEK';
    case 'Alan İstatistik':
      return 'İST';
    default:
      final cleaned = lessonName
          .replaceFirst('Alan ', '')
          .replaceFirst('ÖABT ', '')
          .trim();
      if (cleaned.length <= 3) return cleaned.toUpperCase();
      return cleaned.substring(0, 3).toUpperCase();
  }
}

/// İstatistik sayfası: analist Tuğrul sahnesi, kapsam filtresi, lig/seri özeti,
/// KPI metrikleri, rozetler, haftalık sıralama, ders başarı grafiği, ustalık durumu ve test arşivi.
class StatsScreen extends ConsumerStatefulWidget {
  const StatsScreen({super.key});

  @override
  ConsumerState<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends ConsumerState<StatsScreen> {
  bool _tourRequested = false;

  /// İstatistik sekmesinin ilk ziyaretinde lig sistemi ipucunu dener.
  void _maybeRequestTour() {
    if (_tourRequested) return;
    _tourRequested = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      TourLauncher.maybeShowContextual(context, ref, TourDefinitions.stats);
    });
  }

  bool _onlyActiveScope = true;

  // Ağır analitik hesaplamaları yalnızca state/kapsam değiştiğinde yeniden üret.
  StudyStatsState? _cachedStats;
  String? _cachedScope;
  bool? _cachedOnlyActiveScope;
  String? _cachedCurriculumKey;
  late StatsAnalyticsSnapshot _cachedAnalytics;
  late List<LessonComparisonRow> _cachedLessonRows;
  late StudyHeatmapData _cachedHeatmap;

  void _ensureAnalyticsCache({
    required StudyStatsState stats,
    required ScopedStatsSummary summary,
    required String? activeScope,
    required ExamCurriculum curriculum,
  }) {
    final curriculumKey = curriculum.allLessons.map((l) => l.name).join('|');
    if (identical(_cachedStats, stats) &&
        _cachedScope == activeScope &&
        _cachedOnlyActiveScope == _onlyActiveScope &&
        _cachedCurriculumKey == curriculumKey) {
      return;
    }
    _cachedStats = stats;
    _cachedScope = activeScope;
    _cachedOnlyActiveScope = _onlyActiveScope;
    _cachedCurriculumKey = curriculumKey;
    _cachedAnalytics = StatsAnalyticsSnapshot.compute(
      stats: stats,
      summary: summary,
    );
    _cachedLessonRows = buildLessonComparisonRows(
      summary: summary,
      curriculum: curriculum,
      includeAllSolved: !_onlyActiveScope,
    );
    _cachedHeatmap = StudyHeatmapData.build(summary.sessions, weeks: 12);
  }

  @override
  Widget build(BuildContext context) {
    _maybeRequestTour();
    final stats = ref.watch(studyStatsProvider);
    final selection = readOrWatchExamSelection(ref);
    final curriculum = readOrWatchCurriculum(ref);
    final activeScope = _onlyActiveScope ? selection.scopeKey : null;
    final summary = stats.statsSummaryForScope(activeScope);
    _ensureAnalyticsCache(
      stats: stats,
      summary: summary,
      activeScope: activeScope,
      curriculum: curriculum,
    );
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final isWideTablet = ResponsiveBreakpoints.isWideTablet(context);
    final isLargeTablet = ResponsiveBreakpoints.isLargeTablet(context);

    final headerRow = Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'İstatistiklerin',
                  style: textTheme.headlineMedium?.copyWith(
                    color: colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Net eğiliminiz, çalışma istikrarınız ve haftalık lig gelişiminiz.',
                  style: textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          TugrulAvatar(
            mood: TugrulMood.analyst,
            size: 62,
            tooltip: 'İstatistik & Ölçme Notları',
            onTap: () =>
                TugrulTipsSheet.show(context, mood: TugrulMood.analyst),
          ),
        ],
      ),
    );

    final scopeChips = Material(
      type: MaterialType.transparency,
      child: KadroFilterChips<bool>(
        wrap: true,
        runSpacing: 6,
        selectedValue: _onlyActiveScope,
        onSelected: (value) => setState(() => _onlyActiveScope = value),
        options: [
          KadroFilterOption(
            key: const ValueKey('stats_scope_filter_active'),
            value: true,
            label: 'Aktif Sınav · ${selection.family.shortLabel}',
          ),
          const KadroFilterOption(
            key: ValueKey('stats_scope_filter_all'),
            value: false,
            label: 'Tüm Çalışmalar',
          ),
        ],
      ),
    );

    if (isWideTablet) {
      return ResponsivePageFrame(
        showScrollbar: true,
        child: ListView(
          padding: AppSpacing.pagePadding(context),
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(child: headerRow),
                const SizedBox(width: 16),
                scopeChips,
              ],
            ),
            AppSpacing.gapMd,
            StatsKpiGrid(analytics: _cachedAnalytics),
            AppSpacing.gapMd,
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: isLargeTablet ? 7 : 6,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (summary.weakestLesson != 'Henüz veri yok') ...[
                        _WeakLessonActionCard(
                          weakestLesson: summary.weakestLesson,
                          selection: selection,
                        ),
                        AppSpacing.gapMd,
                      ],
                      StatsTrendChartCard(sessions: summary.sessions),
                      AppSpacing.gapMd,
                      StatsLessonComparisonCard(rows: _cachedLessonRows),
                      AppSpacing.gapMd,
                      _LessonAccuracyChartCard(
                        summary: summary,
                        curriculum: curriculum,
                        includeAllSolvedLessons: !_onlyActiveScope,
                      ),
                      AppSpacing.gapMd,
                      _MasteryHeatmapCard(
                        summary: summary,
                        curriculum: curriculum,
                        includeAllSolvedLessons: !_onlyActiveScope,
                      ),
                    ],
                  ),
                ),
                SizedBox(width: isLargeTablet ? 20 : 16),
                Expanded(
                  flex: 5,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      StudyActivityHeatmapCard(
                        data: _cachedHeatmap,
                        streakDays: stats.streakDays,
                      ),
                      AppSpacing.gapMd,
                      LeagueJourneyCard(analytics: _cachedAnalytics),
                      AppSpacing.gapMd,
                      _LeaderboardCard(
                        stats: stats,
                        examFamily: selection.family,
                      ),
                      AppSpacing.gapMd,
                      _AchievementsCard(stats: stats),
                      AppSpacing.gapMd,
                      _RecentSessionsCard(stats: stats, summary: summary),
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
      showScrollbar: true,
      child: ListView(
        cacheExtent: 1400,
        padding: AppSpacing.pagePadding(context),
        children: [
          headerRow,
          const SizedBox(height: 8),
          scopeChips,
          AppSpacing.gapMd,
          StatsKpiGrid(analytics: _cachedAnalytics),
          if (summary.weakestLesson != 'Henüz veri yok') ...[
            AppSpacing.gapSm,
            _WeakLessonActionCard(
              weakestLesson: summary.weakestLesson,
              selection: selection,
            ),
          ],
          AppSpacing.gapMd,
          StatsTrendChartCard(sessions: summary.sessions),
          AppSpacing.gapMd,
          StatsLessonComparisonCard(rows: _cachedLessonRows),
          AppSpacing.gapMd,
          StudyActivityHeatmapCard(
            data: _cachedHeatmap,
            streakDays: stats.streakDays,
          ),
          AppSpacing.gapMd,
          LeagueJourneyCard(analytics: _cachedAnalytics),
          AppSpacing.gapMd,
          _LeaderboardCard(stats: stats, examFamily: selection.family),
          AppSpacing.gapMd,
          _AchievementsCard(stats: stats),
          AppSpacing.gapMd,
          _LessonAccuracyChartCard(
            summary: summary,
            curriculum: curriculum,
            includeAllSolvedLessons: !_onlyActiveScope,
          ),
          AppSpacing.gapMd,
          _MasteryHeatmapCard(
            summary: summary,
            curriculum: curriculum,
            includeAllSolvedLessons: !_onlyActiveScope,
          ),
          AppSpacing.gapMd,
          _RecentSessionsCard(stats: stats, summary: summary),
        ],
      ),
    );
  }
}

class _AchievementsCard extends ConsumerWidget {
  final StudyStatsState stats;

  const _AchievementsCard({required this.stats});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final textTheme = theme.textTheme;

    // Profil ile AYNI rozet kataloğu (tek kaynak: AchievementBadge).
    final extras =
        ref.watch(achievementExtrasProvider).value ?? const AchievementExtras();
    final badges = AchievementBadge.calculateBadges(stats, extras: extras);
    final unlockedCount = badges.where((b) => b.isUnlocked).length;

    return TactileCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    PhosphorIcon(
                      PhosphorIconsRegular.medal,
                      color: colorScheme.tertiary,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'KPSS Başarım Rozetleri',
                        style: textTheme.titleMedium,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '$unlockedCount / ${badges.length} Açık',
                style: textTheme.labelSmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final badge in badges)
                Tooltip(
                  message: badge.isUnlocked
                      ? '${badge.displayTitle} · Kazanıldı'
                      : '${badge.displayTitle} · ${badge.progressText}',
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: badge.isUnlocked
                          ? colorScheme.primaryContainer.withAlpha(110)
                          : colorScheme.surfaceContainerLow,
                      border: Border.all(
                        color: badge.isUnlocked
                            ? colorScheme.primary.withAlpha(140)
                            : colorScheme.outlineVariant,
                      ),
                    ),
                    child: Center(
                      child: PhosphorIcon(
                        badge.icon,
                        size: 20,
                        color: badge.isUnlocked
                            ? colorScheme.primary
                            : colorScheme.outline,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LeaderboardCard extends StatefulWidget {
  final StudyStatsState stats;
  final KpssExamFamily examFamily;

  const _LeaderboardCard({required this.stats, required this.examFamily});

  @override
  State<_LeaderboardCard> createState() => _LeaderboardCardState();
}

class _LeaderboardCardState extends State<_LeaderboardCard> {
  final CloudSyncRepository _cloudSync = const CloudSyncRepository();
  late Future<List<LeaderboardEntry>> _leaderboardFuture;

  @override
  void initState() {
    super.initState();
    _leaderboardFuture = _cloudSync.fetchLeaderboard(
      examFamily: widget.examFamily.key,
    );
  }

  @override
  void didUpdateWidget(covariant _LeaderboardCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.examFamily != widget.examFamily) {
      _leaderboardFuture = _cloudSync.fetchLeaderboard(
        examFamily: widget.examFamily.key,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final textTheme = theme.textTheme;

    return TactileCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    PhosphorIcon(
                      PhosphorIconsRegular.crown,
                      color: colorScheme.tertiary,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Haftalık Lig',
                        style: textTheme.titleMedium,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 145),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: KadroBadge(
                    label: '${widget.examFamily.shortLabel} · Bu Hafta',
                    tone: KadroBadgeTone.secondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          FutureBuilder<List<LeaderboardEntry>>(
            future: _leaderboardFuture,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const KadroSkeletonList(
                  itemCount: 3,
                  padding: EdgeInsets.zero,
                );
              }

              if (snapshot.hasError) {
                return KadroErrorState.network(
                  title: 'Sıralama yüklenemedi',
                  description: 'Yerel ilerlemeniz güvende. Bağlantıyı kontrol edip tekrar deneyin.',
                  onRetry: () {
                    setState(() {
                      _leaderboardFuture = _cloudSync.fetchLeaderboard(
                        examFamily: widget.examFamily.key,
                      );
                    });
                  },
                );
              }

              final rawEntries = List<LeaderboardEntry>.from(
                snapshot.data ?? [],
              );
              String? currentDisplayName;
              try {
                final auth = ProviderScope.containerOf(
                  context,
                  listen: false,
                ).read(authProvider);
                if (auth.isAuthenticated &&
                    auth.displayName.trim().isNotEmpty) {
                  currentDisplayName = auth.displayName.trim();
                }
              } catch (_) {}

              // Sunucudan gelen listede kullanıcının kendi satırı zaten varsa
              // çift görünmesini önle (kendi satırı aşağıda vurgulu eklenir).
              var removedSelf = false;
              final entries = <LeaderboardEntry>[];
              for (final entry in rawEntries) {
                final isSelfDuplicate =
                    !removedSelf &&
                    currentDisplayName != null &&
                    entry.displayName.trim().toLowerCase() ==
                        currentDisplayName.toLowerCase() &&
                    entry.totalXp == widget.stats.totalXp;
                if (isSelfDuplicate) {
                  removedSelf = true;
                  continue;
                }
                entries.add(entry);
              }

              final userEntry = LeaderboardEntry(
                displayName: currentDisplayName != null
                    ? 'Siz ($currentDisplayName)'
                    : 'Siz',
                totalXp: widget.stats.totalXp,
                leagueTier: widget.stats.leagueTier,
              );

              final allEntries = [...entries, userEntry];
              allEntries.sort((a, b) => b.totalXp.compareTo(a.totalXp));

              final visibleEntries = allEntries.take(5).toList();
              return Column(
                children: [
                  for (var i = 0; i < visibleEntries.length; i++) ...[
                    if (i > 0) const Divider(height: 1),
                    _LeaderboardRow(
                      rank: i + 1,
                      item: visibleEntries[i],
                      isCurrentUser: identical(visibleEntries[i], userEntry),
                    ),
                  ],
                  if (entries.isEmpty) ...[
                    const SizedBox(height: 10),
                    Text(
                      'Bu hafta sıralamada henüz başka aday yok. Soru çözdükçe XP kazanır, ligde yerinizi alırsınız.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _LeaderboardRow extends StatelessWidget {
  final int rank;
  final LeaderboardEntry item;
  final bool isCurrentUser;

  const _LeaderboardRow({
    required this.rank,
    required this.item,
    required this.isCurrentUser,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    final Color? medalBg = switch (rank) {
      1 => colorScheme.tertiaryContainer,
      2 => colorScheme.surfaceContainerHighest,
      3 => colorScheme.secondaryContainer,
      _ => null,
    };
    final Color medalFg = switch (rank) {
      1 => colorScheme.onTertiaryContainer,
      2 => colorScheme.onSurface,
      3 => colorScheme.onSecondaryContainer,
      _ => colorScheme.onSurfaceVariant,
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
      decoration: BoxDecoration(
        color: isCurrentUser
            ? colorScheme.primaryContainer.withValues(alpha: 0.45)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        border: isCurrentUser
            ? Border.all(
                color: colorScheme.primary.withValues(alpha: 0.5),
                width: 1.2,
              )
            : null,
      ),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 26,
            alignment: Alignment.center,
            decoration: medalBg != null
                ? BoxDecoration(
                    color: medalBg,
                    borderRadius: BorderRadius.circular(8),
                  )
                : null,
            child: Text(
              '$rank.',
              style: textTheme.labelLarge?.copyWith(
                color: medalFg,
                fontWeight: rank <= 3 ? FontWeight.w800 : FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodyMedium?.copyWith(
                    fontWeight: isCurrentUser
                        ? FontWeight.w700
                        : FontWeight.w500,
                    color: isCurrentUser
                        ? colorScheme.primary
                        : colorScheme.onSurface,
                  ),
                ),
                Text(
                  item.leagueTier,
                  style: textTheme.labelSmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ],
            ),
          ),
          Text(
            '${item.totalXp} XP',
            style: textTheme.labelMedium?.copyWith(
              color: isCurrentUser
                  ? colorScheme.primary
                  : colorScheme.onSurface,
              fontWeight: isCurrentUser ? FontWeight.w700 : FontWeight.w600,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _MasteryHeatmapCard extends StatelessWidget {
  final ScopedStatsSummary summary;
  final ExamCurriculum curriculum;
  final bool includeAllSolvedLessons;

  const _MasteryHeatmapCard({
    required this.summary,
    required this.curriculum,
    this.includeAllSolvedLessons = false,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    final seenNames = <String>{};
    final lessons = <(String, String)>[];
    for (final spec in curriculum.allLessons) {
      if (seenNames.add(spec.name)) {
        lessons.add((
          '${_abbreviateLesson(spec.name)} · ${spec.name}',
          spec.name,
        ));
      }
    }
    if (includeAllSolvedLessons) {
      for (final name in summary.solvedByLesson.keys) {
        if (seenNames.add(name)) {
          lessons.add(('${_abbreviateLesson(name)} · $name', name));
        }
      }
    }

    return TactileCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              PhosphorIcon(
                PhosphorIconsRegular.shieldCheck,
                color: colorScheme.primary,
                size: 18,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Ders Ustalık Isı Haritası',
                  style: textTheme.titleMedium,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ...lessons.map((item) {
            final displayName = item.$1;
            final keyName = item.$2;
            final label = summary.lessonMasteryLabel(keyName);

            Color badgeBg;
            Color badgeText;
            if (label.startsWith('Usta')) {
              badgeBg = colorScheme.secondaryContainer;
              badgeText = colorScheme.onSecondaryContainer;
            } else if (label.startsWith('Gelişiyor')) {
              badgeBg = colorScheme.primaryContainer;
              badgeText = colorScheme.onPrimaryContainer;
            } else if (label.startsWith('Kritik')) {
              badgeBg = colorScheme.errorContainer;
              badgeText = colorScheme.onErrorContainer;
            } else {
              badgeBg = colorScheme.surfaceContainerLow;
              badgeText = colorScheme.onSurfaceVariant;
            }

            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      displayName,
                      style: textTheme.bodyMedium,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  KadroBadge(
                    label: label,
                    backgroundColor: badgeBg,
                    foregroundColor: badgeText,
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}

class _RecentSessionsCard extends StatelessWidget {
  final StudyStatsState stats;
  final ScopedStatsSummary summary;

  const _RecentSessionsCard({required this.stats, required this.summary});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final sessions = summary.sessions;

    return TactileCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'Çözülen Testler Arşivi (${sessions.length})',
                  style: textTheme.titleMedium,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              TextButton(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const QuizHistoryScreen(),
                    ),
                  );
                },
                child: const Text('Tümünü Gör'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (sessions.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                'Bu sınav kapsamı için henüz tamamlanmış bir test oturumu yok.',
                style: textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            )
          else
            ...sessions.take(3).map((s) {
              return InkWell(
                borderRadius: BorderRadius.circular(6),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => QuizSessionDetailScreen(session: s),
                    ),
                  );
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 7,
                    horizontal: 2,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          s.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      Text(
                        'Net: ${s.netScore.toStringAsFixed(2)}  (+${s.earnedXp} XP)',
                        style: textTheme.labelSmall?.copyWith(
                          color: colorScheme.primary,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}

const double _chartHeight = 170;
const double _chartTopPad = 8;
const double _bottomTitlesHeight = 28;
const double _minSlotWidth = 44;

/// Başarı grafiğinin sabit duran sol yüzde ekseni (0 / 50 / 100).
/// Üstteki "100" etiketi yarım kesilmesin diye [topPad] kadar boşluk bırakır.
class _FixedPercentAxis extends StatelessWidget {
  final double plotHeight;
  final double topPad;
  final double bottomPad;

  const _FixedPercentAxis({
    required this.plotHeight,
    required this.topPad,
    required this.bottomPad,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final style = Theme.of(context).textTheme.labelSmall?.copyWith(
      color: colorScheme.onSurfaceVariant,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    const labelHeight = 16.0;
    return ExcludeSemantics(
      child: SizedBox(
        width: 32,
        height: topPad + plotHeight + bottomPad,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            for (final v in const [0, 50, 100])
              Positioned(
                right: 6,
                top: topPad + plotHeight * (1 - v / 100) - labelHeight / 2,
                height: labelHeight,
                child: Text('$v', style: style),
              ),
          ],
        ),
      ),
    );
  }
}

class _LessonAccuracyChartCard extends StatelessWidget {
  final ScopedStatsSummary summary;
  final ExamCurriculum curriculum;
  final bool includeAllSolvedLessons;

  const _LessonAccuracyChartCard({
    required this.summary,
    required this.curriculum,
    this.includeAllSolvedLessons = false,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    final lessonNames = <String>[];
    final seen = <String>{};
    for (final spec in curriculum.allLessons) {
      if (seen.add(spec.name)) {
        lessonNames.add(spec.name);
      }
    }
    if (includeAllSolvedLessons) {
      for (final name in summary.solvedByLesson.keys) {
        if (seen.add(name)) {
          lessonNames.add(name);
        }
      }
    }
    if (lessonNames.isEmpty) {
      lessonNames.addAll(const [
        'Tarih',
        'Coğrafya',
        'Vatandaşlık',
        'Güncel Bilgiler',
      ]);
    }

    final barColors = [
      colorScheme.tertiary,
      colorScheme.secondary,
      colorScheme.primary,
      colorScheme.error,
    ];

    final accessibleSummary = summary.totalSolved == 0
        ? 'Ders bazlı başarı oranı grafiği: Henüz çözülmüş soru bulunmuyor.'
        : lessonNames
              .map(
                (name) => '$name yüzde ${summary.lessonAccuracyPercent(name)}',
              )
              .join(', ');

    return TactileCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Ders Bazlı Başarı Oranı (%)',
                  style: textTheme.titleMedium,
                ),
              ),
              if (summary.totalSolved == 0)
                Text(
                  'Henüz veri yok',
                  style: textTheme.labelSmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
          if (summary.totalSolved == 0) ...[
            const SizedBox(height: 4),
            Text(
              'İlk testinizi çözdüğünüzde ders doğruluk sütunları burada görünecek.',
              style: textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: 16),
          Semantics(
            label: accessibleSummary,
            child: SizedBox(
              height: _chartHeight + _chartTopPad,
              // Sol eksen kaydırılan alanın DIŞINDA sabit durur; yalnızca
              // sütunlar yatay kayar (Web karşılığı: `position: sticky; left: 0`).
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _FixedPercentAxis(
                    plotHeight: _chartHeight - _bottomTitlesHeight,
                    topPad: _chartTopPad,
                    bottomPad: _bottomTitlesHeight,
                  ),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final minWidth = math.max(
                          constraints.maxWidth,
                          lessonNames.length * _minSlotWidth,
                        );
                        final chart = Padding(
                          padding: const EdgeInsets.only(top: _chartTopPad),
                          child: SizedBox(
                            width: minWidth,
                            height: _chartHeight,
                            child: RepaintBoundary(
                              child: BarChart(
                                BarChartData(
                                  maxY: 100,
                                  barTouchData: BarTouchData(
                                    enabled: true,
                                    handleBuiltInTouches: true,
                                    touchTooltipData: BarTouchTooltipData(
                                      getTooltipColor: (_) =>
                                          colorScheme.onSurface,
                                      tooltipBorderRadius:
                                          BorderRadius.circular(10),
                                      fitInsideHorizontally: true,
                                      fitInsideVertically: true,
                                      getTooltipItem:
                                          (group, groupIndex, rod, rodIndex) {
                                            if (groupIndex < 0 ||
                                                groupIndex >=
                                                    lessonNames.length) {
                                              return null;
                                            }
                                            final lessonName =
                                                lessonNames[groupIndex];
                                            final pct = summary
                                                .lessonAccuracyPercent(
                                                  lessonName,
                                                );
                                            final solved =
                                                summary
                                                    .solvedByLesson[lessonName] ??
                                                0;
                                            return BarTooltipItem(
                                              '$lessonName\n%$pct · $solved soru',
                                              (textTheme.labelSmall ??
                                                      const TextStyle())
                                                  .copyWith(
                                                    color: colorScheme.surface,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                            );
                                          },
                                    ),
                                  ),
                                  borderData: FlBorderData(show: false),
                                  gridData: FlGridData(
                                    show: true,
                                    drawVerticalLine: false,
                                    horizontalInterval: 25,
                                    getDrawingHorizontalLine: (value) => FlLine(
                                      color: colorScheme.outlineVariant,
                                      strokeWidth: 0.8,
                                    ),
                                  ),
                                  titlesData: FlTitlesData(
                                    leftTitles: const AxisTitles(
                                      sideTitles: SideTitles(showTitles: false),
                                    ),
                                    topTitles: const AxisTitles(
                                      sideTitles: SideTitles(showTitles: false),
                                    ),
                                    rightTitles: const AxisTitles(
                                      sideTitles: SideTitles(showTitles: false),
                                    ),
                                    bottomTitles: AxisTitles(
                                      sideTitles: SideTitles(
                                        showTitles: true,
                                        reservedSize: _bottomTitlesHeight,
                                        getTitlesWidget: (value, meta) {
                                          final idx = value.toInt();
                                          final label =
                                              (idx >= 0 &&
                                                  idx < lessonNames.length)
                                              ? _abbreviateLesson(
                                                  lessonNames[idx],
                                                )
                                              : '';
                                          return SideTitleWidget(
                                            meta: meta,
                                            child: Text(
                                              label,
                                              style: textTheme.labelMedium
                                                  ?.copyWith(
                                                    color: colorScheme
                                                        .onSurfaceVariant,
                                                  ),
                                            ),
                                          );
                                        },
                                      ),
                                    ),
                                  ),
                                  barGroups: [
                                    for (var i = 0; i < lessonNames.length; i++)
                                      BarChartGroupData(
                                        x: i,
                                        barRods: [
                                          BarChartRodData(
                                            toY: summary
                                                .lessonAccuracyPercent(
                                                  lessonNames[i],
                                                )
                                                .toDouble(),
                                            color:
                                                barColors[i % barColors.length],
                                            width: 22,
                                            borderRadius: BorderRadius.circular(
                                              6,
                                            ),
                                            backDrawRodData:
                                                BackgroundBarChartRodData(
                                                  show: true,
                                                  toY: 100,
                                                  color: colorScheme
                                                      .surfaceContainerHighest,
                                                ),
                                          ),
                                        ],
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                        if (minWidth > constraints.maxWidth) {
                          return SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: chart,
                          );
                        }
                        return chart;
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _WeakLessonActionCard extends StatelessWidget {
  final String weakestLesson;
  final ExamSelection selection;

  const _WeakLessonActionCard({
    required this.weakestLesson,
    required this.selection,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return TactileCard(
      borderColor: colorScheme.tertiary.withAlpha(140),
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          PhosphorIcon(
            PhosphorIconsRegular.warningCircle,
            color: colorScheme.tertiary,
            size: 20,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Zayıf Konuyu Güçlendir (10 Soru)',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '$weakestLesson dersindeki eksiklerinizi kapatın.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          OutlinedButton(
            onPressed: () {
              Navigator.of(context, rootNavigator: true).push(
                MaterialPageRoute(
                  builder: (_) => QuizScreen(
                    lessonFilter: weakestLesson,
                    examSelection: selection,
                    customTitle: '$weakestLesson — Zayıf Konu Testi',
                    limit: 10,
                  ),
                ),
              );
            },
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 36),
              padding: const EdgeInsets.symmetric(horizontal: 12),
            ),
            child: const Text('10 Soru'),
          ),
        ],
      ),
    );
  }
}
