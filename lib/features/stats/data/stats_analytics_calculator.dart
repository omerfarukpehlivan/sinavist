import 'dart:math' as math;

import 'package:sinavist/features/lessons/data/models/exam_curriculum.dart';
import 'package:sinavist/features/stats/data/league_tiers.dart';
import 'package:sinavist/features/stats/data/models/quiz_session_record.dart';
import 'package:sinavist/features/stats/data/study_stats_notifier.dart';

/// KPSS B Grubu hedef soru başı süre: 120 soru / 130 dk ≈ 65 sn.
///
/// Web Karşılığı: `KPSS_TARGET_SECONDS_PER_QUESTION = 65` (`stats-analytics-workspace.tsx`).
const int kpssTargetSecondsPerQuestion = 65;

/// Ortalama bir 10 soruluk testten beklenen XP (tahmini "kalan test" hesabı için).
const int _estimatedXpPerTest = 150;

enum StatsTrendMetric { net, accuracy }

enum StatsTrendRange { days7, days30, all }

enum LessonCompareMode { mastery, breakdown }

const List<String> _shortTurkishMonths = <String>[
  'Oca',
  'Şub',
  'Mar',
  'Nis',
  'May',
  'Haz',
  'Tem',
  'Ağu',
  'Eyl',
  'Eki',
  'Kas',
  'Ara',
];

/// Verilen [DateTime]'ı Türkiye saatine (UTC+3) çevirir.
DateTime toTurkeyTime(DateTime dt) => dt.toUtc().add(const Duration(hours: 3));

/// Türkiye takvim gününü `YYYY-MM-DD` anahtarına dönüştürür.
String toTurkeyIsoDate(DateTime dt) {
  final tr = toTurkeyTime(dt);
  final y = tr.year.toString().padLeft(4, '0');
  final m = tr.month.toString().padLeft(2, '0');
  final d = tr.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

/// Kısa Türkçe tarih etiketi döner (ör. `"3 Ara"`).
String formatShortTurkishDate(DateTime dt) {
  final tr = toTurkeyTime(dt);
  final monthLabel = _shortTurkishMonths[(tr.month - 1).clamp(0, 11)];
  return '${tr.day} $monthLabel';
}

/// Kısa Türkçe ay adı döner (1..12 -> `"Oca"`..`"Ara"`).
String shortTurkishMonth(int month) =>
    _shortTurkishMonths[(month - 1).clamp(0, 11)];

/// Dashboard üst KPI kartları için önceden hesaplanmış anlık özet.
class StatsAnalyticsSnapshot {
  final int totalXp;
  final LeagueProgress leagueProgress;
  final int estimatedTestsToNextTier;
  final int totalSolved;
  final int totalCorrect;
  final int totalWrong;
  final int totalEmpty;
  final int accuracyPercent;
  final double? avgNet;
  final double? netDelta;
  final List<double> sparklineNets;
  final int? avgSecondsPerQuestion;
  final bool isOnExamPace;
  final int streakDays;

  const StatsAnalyticsSnapshot({
    required this.totalXp,
    required this.leagueProgress,
    required this.estimatedTestsToNextTier,
    required this.totalSolved,
    required this.totalCorrect,
    required this.totalWrong,
    required this.totalEmpty,
    required this.accuracyPercent,
    required this.avgNet,
    required this.netDelta,
    required this.sparklineNets,
    required this.avgSecondsPerQuestion,
    required this.isOnExamPace,
    required this.streakDays,
  });

  factory StatsAnalyticsSnapshot.compute({
    required StudyStatsState stats,
    required ScopedStatsSummary summary,
  }) {
    final sessions = summary.sessions;
    final leagueProgress = LeagueTiers.progressFor(stats.totalXp);
    final testsToNext = leagueProgress.xpToNext <= 0
        ? 0
        : (leagueProgress.xpToNext / _estimatedXpPerTest).ceil();

    final sessionQuestions = sessions.fold<int>(
      0,
      (sum, s) => sum + math.max(0, s.totalQuestions),
    );
    final sessionDuration = sessions.fold<int>(
      0,
      (sum, s) => sum + math.max(0, s.durationSeconds),
    );
    final sessionEmpty = sessions.fold<int>(
      0,
      (sum, s) => sum + math.max(0, s.emptyCount),
    );

    final double? avgNet = sessions.isEmpty
        ? null
        : sessions.fold<double>(0.0, (sum, s) => sum + s.netScore) /
              sessions.length;

    // Web ile birebir aynı eğilim kuralı: en az 4 oturumda son N vs önceki N
    double? netDelta;
    if (sessions.length >= 4) {
      final half = math.min(5, sessions.length ~/ 2);
      final recentAvg =
          sessions.take(half).fold<double>(0.0, (sum, s) => sum + s.netScore) /
          half;
      final prevAvg =
          sessions
              .skip(half)
              .take(half)
              .fold<double>(0.0, (sum, s) => sum + s.netScore) /
          half;
      netDelta = double.parse((recentAvg - prevAvg).toStringAsFixed(2));
    }

    final sparklineNets = sessions
        .take(10)
        .toList(growable: false)
        .reversed
        .map((s) => s.netScore)
        .toList(growable: false);

    int? avgSec;
    if (sessionQuestions > 0 && sessionDuration > 0) {
      avgSec = (sessionDuration / sessionQuestions).round();
    } else if (stats.totalSolved > 0 && stats.totalTimeSeconds > 0) {
      avgSec = stats.averageSecondsPerQuestion;
    }

    final onPace = avgSec == null || avgSec <= kpssTargetSecondsPerQuestion;

    return StatsAnalyticsSnapshot(
      totalXp: stats.totalXp,
      leagueProgress: leagueProgress,
      estimatedTestsToNextTier: testsToNext,
      totalSolved: summary.totalSolved,
      totalCorrect: summary.totalCorrect,
      totalWrong: summary.totalWrong,
      totalEmpty: sessionEmpty,
      accuracyPercent: summary.accuracyPercent,
      avgNet: avgNet,
      netDelta: netDelta,
      sparklineNets: sparklineNets,
      avgSecondsPerQuestion: avgSec,
      isOnExamPace: onPace,
      streakDays: stats.streakDays,
    );
  }
}

/// Net / Doğruluk trend çizgi grafiği için tek oturum noktası.
class TrendSessionPoint {
  final int index;
  final String dateLabel;
  final String title;
  final String lesson;
  final double net;
  final int accuracyPercent;
  final int correct;
  final int wrong;
  final int empty;

  const TrendSessionPoint({
    required this.index,
    required this.dateLabel,
    required this.title,
    required this.lesson,
    required this.net,
    required this.accuracyPercent,
    required this.correct,
    required this.wrong,
    required this.empty,
  });
}

/// Seçili zaman aralığındaki oturumları kronolojik trend noktalarına dönüştürür.
List<TrendSessionPoint> buildTrendPoints(
  List<QuizSessionRecord> sessions,
  StatsTrendRange range, {
  DateTime? now,
}) {
  if (sessions.isEmpty) return const [];
  final reference = now ?? DateTime.now();
  final cutoff = switch (range) {
    StatsTrendRange.days7 => reference.subtract(const Duration(days: 7)),
    StatsTrendRange.days30 => reference.subtract(const Duration(days: 30)),
    StatsTrendRange.all => null,
  };

  final filtered = sessions.where((s) {
    if (cutoff == null) return true;
    return !s.completedAt.isBefore(cutoff);
  }).toList();

  filtered.sort((a, b) => a.completedAt.compareTo(b.completedAt));

  return [
    for (var i = 0; i < filtered.length; i++)
      () {
        final s = filtered[i];
        final answered = s.correctCount + s.wrongCount;
        final acc = answered == 0
            ? 0
            : ((s.correctCount / answered) * 100).round();
        return TrendSessionPoint(
          index: i,
          dateLabel: formatShortTurkishDate(s.completedAt),
          title: s.title,
          lesson: s.lesson,
          net: s.netScore,
          accuracyPercent: acc,
          correct: s.correctCount,
          wrong: s.wrongCount,
          empty: s.emptyCount,
        );
      }(),
  ];
}

/// Ders bazlı karşılaştırma satırı (`Ustalık %` veya `D / Y / B`).
class LessonComparisonRow {
  final String lesson;
  final String shortLabel;
  final int solved;
  final int correct;
  final int wrong;
  final int empty;
  final int accuracyPercent;

  const LessonComparisonRow({
    required this.lesson,
    required this.shortLabel,
    required this.solved,
    required this.correct,
    required this.wrong,
    required this.empty,
    required this.accuracyPercent,
  });

  int get totalWithEmpty => correct + wrong + empty;
}

String shortLessonDisplayName(String name) {
  final lower = name.toLowerCase();
  if (lower.contains('güncel') || lower.contains('guncel')) return 'Güncel';
  if (lower.contains('matematik')) return 'Matematik';
  if (lower.contains('türkçe') || lower.contains('turkce')) return 'Türkçe';
  if (lower.contains('tarih')) return 'Tarih';
  if (lower.contains('coğrafya') || lower.contains('cografya')) {
    return 'Coğrafya';
  }
  if (lower.contains('vatandaşlık') || lower.contains('vatandaslik')) {
    return 'Vatandaşlık';
  }
  return name;
}

/// 6 temel KPSS dersi (+ aktif müfredat dersleri) için karşılaştırma satırlarını üretir.
List<LessonComparisonRow> buildLessonComparisonRows({
  required ScopedStatsSummary summary,
  required ExamCurriculum curriculum,
  bool includeAllSolved = false,
}) {
  final orderedLessons = <String>[];
  final seen = <String>{};

  for (final spec in curriculum.allLessons) {
    if (seen.add(spec.name)) {
      orderedLessons.add(spec.name);
    }
  }
  const coreKpss = <String>[
    'Türkçe',
    'Matematik',
    'Tarih',
    'Coğrafya',
    'Vatandaşlık',
    'Güncel Bilgiler',
  ];
  for (final name in coreKpss) {
    if (seen.add(name)) {
      orderedLessons.add(name);
    }
  }
  if (includeAllSolved) {
    for (final name in summary.solvedByLesson.keys) {
      if (seen.add(name)) {
        orderedLessons.add(name);
      }
    }
  }

  final emptyByLesson = <String, int>{};
  for (final s in summary.sessions) {
    if (s.emptyCount > 0) {
      emptyByLesson[s.lesson] = (emptyByLesson[s.lesson] ?? 0) + s.emptyCount;
    }
  }

  return orderedLessons
      .map((lesson) {
        final solved = summary.solvedByLesson[lesson] ?? 0;
        final correct = summary.correctByLesson[lesson] ?? 0;
        final wrong =
            summary.wrongByLesson[lesson] ?? math.max(0, solved - correct);
        final empty = emptyByLesson[lesson] ?? 0;
        final acc = summary.lessonAccuracyPercent(lesson);
        return LessonComparisonRow(
          lesson: lesson,
          shortLabel: shortLessonDisplayName(lesson),
          solved: solved,
          correct: correct,
          wrong: wrong,
          empty: empty,
          accuracyPercent: acc,
        );
      })
      .toList(growable: false);
}

/// Isı haritasındaki tek bir gün hücresi.
class StudyHeatmapCell {
  final String isoDate;
  final String label;
  final int questions;
  final int sessions;
  final int level; // 0..4
  final bool isToday;

  const StudyHeatmapCell({
    required this.isoDate,
    required this.label,
    required this.questions,
    required this.sessions,
    required this.level,
    required this.isToday,
  });
}

class HeatmapMonthHeader {
  final int colIndex;
  final String label;

  const HeatmapMonthHeader({required this.colIndex, required this.label});
}

/// Son N haftalık (varsayılan 12 hafta = 84 gün) çalışma istikrarı ısı haritası verisi.
class StudyHeatmapData {
  final List<List<StudyHeatmapCell?>> columns;
  final List<HeatmapMonthHeader> monthHeaders;
  final int activeDays;
  final int totalQuestions;

  const StudyHeatmapData({
    required this.columns,
    required this.monthHeaders,
    required this.activeDays,
    required this.totalQuestions,
  });

  static int resolveHeatLevel(int questions) {
    if (questions <= 0) return 0;
    if (questions <= 15) return 1;
    if (questions <= 35) return 2;
    if (questions <= 60) return 3;
    return 4;
  }

  factory StudyHeatmapData.build(
    List<QuizSessionRecord> sessions, {
    int weeks = 12,
    DateTime? now,
  }) {
    final trNow = toTurkeyTime(now ?? DateTime.now());
    final todayNoon = DateTime.utc(trNow.year, trNow.month, trNow.day, 12);
    final todayIso =
        '${todayNoon.year.toString().padLeft(4, '0')}-'
        '${todayNoon.month.toString().padLeft(2, '0')}-'
        '${todayNoon.day.toString().padLeft(2, '0')}';

    final byDay = <String, ({int questions, int sessions})>{};
    for (final s in sessions) {
      final iso = toTurkeyIsoDate(s.completedAt);
      final prev = byDay[iso] ?? (questions: 0, sessions: 0);
      byDay[iso] = (
        questions: prev.questions + math.max(0, s.totalQuestions),
        sessions: prev.sessions + 1,
      );
    }

    // Pazartesi = 0 .. Pazar = 6
    final todayMondayIdx = todayNoon.weekday - 1;
    final totalDays = weeks * 7;
    final startOffset = totalDays - 1 - (6 - todayMondayIdx);
    final startUtc = todayNoon.subtract(Duration(days: startOffset));

    final columns = <List<StudyHeatmapCell?>>[];
    final months = <HeatmapMonthHeader>[];
    var prevMonth = -1;
    var activeDays = 0;
    var totalQuestions = 0;

    for (var w = 0; w < weeks; w++) {
      final col = <StudyHeatmapCell?>[];
      for (var d = 0; d < 7; d++) {
        final cellDate = startUtc.add(Duration(days: w * 7 + d));
        if (cellDate.isAfter(todayNoon)) {
          col.add(null);
          continue;
        }
        final iso =
            '${cellDate.year.toString().padLeft(4, '0')}-'
            '${cellDate.month.toString().padLeft(2, '0')}-'
            '${cellDate.day.toString().padLeft(2, '0')}';

        if (d == 0 && cellDate.month != prevMonth) {
          prevMonth = cellDate.month;
          months.add(
            HeatmapMonthHeader(
              colIndex: w,
              label: shortTurkishMonth(cellDate.month),
            ),
          );
        }

        final stat = byDay[iso];
        final q = stat?.questions ?? 0;
        final sc = stat?.sessions ?? 0;
        if (q > 0) {
          activeDays++;
          totalQuestions += q;
        }

        col.add(
          StudyHeatmapCell(
            isoDate: iso,
            label: '${cellDate.day} ${shortTurkishMonth(cellDate.month)}',
            questions: q,
            sessions: sc,
            level: resolveHeatLevel(q),
            isToday: iso == todayIso,
          ),
        );
      }
      columns.add(col);
    }

    return StudyHeatmapData(
      columns: columns,
      monthHeaders: months,
      activeDays: activeDays,
      totalQuestions: totalQuestions,
    );
  }
}
