import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sinavist/app/theme.dart';
import 'package:sinavist/features/stats/data/models/quiz_session_record.dart';
import 'package:sinavist/features/stats/data/stats_analytics_calculator.dart';
import 'package:sinavist/features/stats/data/study_stats_notifier.dart';
import 'package:sinavist/features/stats/presentation/stats_screen.dart';

void main() {
  group('StatsAnalyticsCalculator birim testleri', () {
    test(
      'netDelta, sparkline, tempo ve ısı haritası seviyeleri doğru hesaplanır',
      () {
        final now = DateTime.utc(2026, 12, 3, 12, 0);
        final sessions = [
          // En yeni 2 oturum: ort net 8.0
          QuizSessionRecord(
            id: 's4',
            title: 'Tarih Test 4',
            lesson: 'Tarih',
            examScope: 'lisans_gygk',
            totalQuestions: 20,
            correctCount: 16,
            wrongCount: 4,
            emptyCount: 0,
            netScore: 8.5,
            earnedXp: 260,
            durationSeconds: 1000, // 50 sn/soru -> Sınav temposunda
            completedAt: now,
          ),
          QuizSessionRecord(
            id: 's3',
            title: 'Türkçe Test 3',
            lesson: 'Türkçe',
            examScope: 'lisans_gygk',
            totalQuestions: 20,
            correctCount: 15,
            wrongCount: 4,
            emptyCount: 1,
            netScore: 7.5,
            earnedXp: 245,
            durationSeconds: 1200,
            completedAt: now.subtract(const Duration(days: 2)),
          ),
          // Önceki 2 oturum: ort net 5.0
          QuizSessionRecord(
            id: 's2',
            title: 'Coğrafya Test 2',
            lesson: 'Coğrafya',
            examScope: 'lisans_gygk',
            totalQuestions: 20,
            correctCount: 11,
            wrongCount: 8,
            emptyCount: 1,
            netScore: 5.5,
            earnedXp: 205,
            durationSeconds: 1100,
            completedAt: now.subtract(const Duration(days: 10)),
          ),
          QuizSessionRecord(
            id: 's1',
            title: 'Matematik Test 1',
            lesson: 'Matematik',
            examScope: 'lisans_gygk',
            totalQuestions: 20,
            correctCount: 10,
            wrongCount: 10,
            emptyCount: 0,
            netScore: 4.5,
            earnedXp: 200,
            durationSeconds: 1100,
            completedAt: now.subtract(const Duration(days: 40)),
          ),
        ];

        final stats = StudyStatsState(
          totalSolved: 80,
          totalCorrect: 52,
          totalWrong: 26,
          totalXp: 350,
          streakDays: 4,
          sessionHistory: sessions,
        );
        final summary = stats.statsSummaryForScope(null);
        final snap = StatsAnalyticsSnapshot.compute(
          stats: stats,
          summary: summary,
        );

        expect(snap.avgNet, closeTo(6.5, 0.01));
        expect(snap.netDelta, closeTo(3.0, 0.01));
        expect(snap.sparklineNets, equals([4.5, 5.5, 7.5, 8.5]));
        expect(snap.avgSecondsPerQuestion, equals(55));
        expect(snap.isOnExamPace, isTrue);
        expect(snap.leagueProgress.current.name, equals('Gümüş Lig'));
        expect(snap.leagueProgress.xpToNext, equals(150));
        expect(snap.estimatedTestsToNextTier, equals(1));

        final trend7 = buildTrendPoints(
          sessions,
          StatsTrendRange.days7,
          now: now,
        );
        expect(trend7.length, equals(2));
        final trend30 = buildTrendPoints(
          sessions,
          StatsTrendRange.days30,
          now: now,
        );
        expect(trend30.length, equals(3));
        final trendAll = buildTrendPoints(
          sessions,
          StatsTrendRange.all,
          now: now,
        );
        expect(trendAll.length, equals(4));

        final heatmap = StudyHeatmapData.build(sessions, weeks: 12, now: now);
        expect(heatmap.columns.length, equals(12));
        expect(heatmap.activeDays, equals(4));
        expect(heatmap.totalQuestions, equals(80));
        expect(StudyHeatmapData.resolveHeatLevel(0), equals(0));
        expect(StudyHeatmapData.resolveHeatLevel(15), equals(1));
        expect(StudyHeatmapData.resolveHeatLevel(35), equals(2));
        expect(StudyHeatmapData.resolveHeatLevel(60), equals(3));
        expect(StudyHeatmapData.resolveHeatLevel(61), equals(4));
      },
    );
  });

  group('StatsScreen Mobil-Öncelikli Dashboard Widget Testleri', () {
    testWidgets(
      '360x640 küçük ekranda Light/Dark tema ve büyük textScaler ile taşmasız render edilir',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        for (final theme in [AppTheme.light, AppTheme.dark]) {
          final container = ProviderContainer();
          addTearDown(container.dispose);

          final notifier = container.read(studyStatsProvider.notifier);
          notifier.recordAnswer(
            lesson: 'Tarih',
            isCorrect: true,
            examScope: 'lisans_gygk',
          );
          notifier.recordAnswer(
            lesson: 'Türkçe',
            isCorrect: false,
            examScope: 'lisans_gygk',
          );
          final now = DateTime.now();
          notifier.recordQuizSession(
            QuizSessionRecord(
              id: 'dash_s1',
              title: 'Tarih Karma 1',
              lesson: 'Tarih',
              examScope: 'lisans_gygk',
              totalQuestions: 20,
              correctCount: 15,
              wrongCount: 4,
              emptyCount: 1,
              netScore: 14.0,
              earnedXp: 245,
              durationSeconds: 1000,
              completedAt: now.subtract(const Duration(days: 2)),
            ),
          );
          notifier.recordQuizSession(
            QuizSessionRecord(
              id: 'dash_s2',
              title: 'Türkçe Karma 2',
              lesson: 'Türkçe',
              examScope: 'lisans_gygk',
              totalQuestions: 20,
              correctCount: 17,
              wrongCount: 3,
              emptyCount: 0,
              netScore: 16.25,
              earnedXp: 270,
              durationSeconds: 1100,
              completedAt: now,
            ),
          );

          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: container,
              child: MaterialApp(
                theme: theme,
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(textScaler: const TextScaler.linear(1.3)),
                  child: child!,
                ),
                home: Scaffold(
                  body: StatsScreen(key: ValueKey(theme.brightness)),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.text('Ortalama Net'), findsOneWidget);
          expect(find.text('Sınav Hızı'), findsOneWidget);

          // Trend grafiğine kaydır ve segmentleri test et
          await tester.scrollUntilVisible(
            find.byKey(const ValueKey('stats_trend_metric_accuracy')),
            200,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pumpAndSettle();
          await tester.tap(
            find.byKey(const ValueKey('stats_trend_metric_accuracy')),
          );
          await tester.pumpAndSettle();
          expect(find.text('Doğruluk % Trendi'), findsOneWidget);
          expect(find.byType(LineChart), findsOneWidget);

          // Ders Bazlı Karşılaştırma ve D / Y / B geçişi
          await tester.scrollUntilVisible(
            find.text('Ders Bazlı Karşılaştırma'),
            200,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pumpAndSettle();
          await tester.tap(
            find.byKey(const ValueKey('stats_lesson_mode_breakdown')),
          );
          await tester.pumpAndSettle();

          // Çalışma İstikrarı Isı Haritası
          await tester.scrollUntilVisible(
            find.text('Çalışma İstikrarı'),
            200,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pumpAndSettle();
          expect(find.text('Çalışma İstikrarı'), findsOneWidget);

          // Lig Yolu
          await tester.scrollUntilVisible(
            find.text('Lig Yolu'),
            200,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pumpAndSettle();
          expect(find.text('Lig Yolu'), findsOneWidget);
          expect(tester.takeException(), isNull);
        }
      },
    );
  });
}
