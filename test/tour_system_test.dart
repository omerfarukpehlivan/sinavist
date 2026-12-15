import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sinavist/app/theme.dart';
import 'package:sinavist/features/stats/data/models/quiz_session_record.dart';
import 'package:sinavist/features/tour/data/tour_progress.dart';
import 'package:sinavist/features/tour/presentation/spotlight_tour.dart';
import 'package:sinavist/features/tour/presentation/starter_checklist_card.dart';
import 'package:sinavist/features/tour/presentation/tour_anchor.dart';
import 'package:sinavist/features/tour/presentation/tour_definitions.dart';
import 'package:sinavist/features/tour/presentation/tour_launcher.dart';
import 'package:sinavist/features/tour/presentation/tour_models.dart';
import 'package:sinavist/features/tour/presentation/welcome_tour_gate.dart';

QuizSessionRecord _session(String mode) => QuizSessionRecord(
  id: mode,
  title: 'Deneme',
  lesson: 'Tarih',
  totalQuestions: 10,
  correctCount: 5,
  wrongCount: 5,
  emptyCount: 0,
  netScore: 3.75,
  earnedXp: 10,
  durationSeconds: 60,
  completedAt: DateTime(2026, 12, 14),
  sessionMode: mode,
);

/// Bir dokunuşla turu açan, sonucu ekrana yazan küçük test sahnesi.
class _TourHarness extends StatefulWidget {
  final TourDefinition definition;

  const _TourHarness({required this.definition});

  @override
  State<_TourHarness> createState() => _TourHarnessState();
}

class _TourHarnessState extends State<_TourHarness> {
  TourOutcome? _outcome;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          const SizedBox(height: 200),
          const TourAnchor(
            id: 'test.anchor',
            child: SizedBox(width: 120, height: 40, child: Text('Hedef')),
          ),
          ElevatedButton(
            onPressed: () async {
              final outcome = await SpotlightTour.show(
                context,
                widget.definition,
              );
              setState(() => _outcome = outcome);
            },
            child: const Text('Turu Aç'),
          ),
          Text('Sonuç: ${_outcome?.name ?? '-'}'),
        ],
      ),
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TourLauncher.resetSession();
  });

  tearDown(TourLauncher.resetSession);

  group('TourProgressNotifier', () {
    test('kurulum bitince karşılama turu ve başlangıç kartı açılır, '
        'kayıt yeniden okunur', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(tourProgressProvider);
      final notifier = container.read(tourProgressProvider.notifier);
      await notifier.ensureLoaded();

      notifier.queueWelcomeTour();
      notifier.markStarterTask(StarterTaskIds.flashcards);
      var state = container.read(tourProgressProvider);
      expect(state.welcomePending, isTrue);
      expect(state.starterEnabled, isTrue);
      expect(state.starterDone, contains(StarterTaskIds.flashcards));

      notifier.markSeen(TourIds.welcome);
      state = container.read(tourProgressProvider);
      expect(state.welcomePending, isFalse);
      expect(state.hasSeen(TourIds.welcome), isTrue);
      await Future<void>.delayed(Duration.zero);

      final fresh = ProviderContainer();
      addTearDown(fresh.dispose);
      fresh.read(tourProgressProvider);
      await fresh.read(tourProgressProvider.notifier).ensureLoaded();
      final reloaded = fresh.read(tourProgressProvider);
      expect(reloaded.isLoaded, isTrue);
      expect(reloaded.hasSeen(TourIds.welcome), isTrue);
      expect(reloaded.welcomePending, isFalse);
      expect(reloaded.starterEnabled, isTrue);
      expect(reloaded.starterDone, contains(StarterTaskIds.flashcards));
    });

    test('karşılama turu görüldükten sonra yeniden kuyruğa girmez', () async {
      SharedPreferences.setMockInitialValues({
        TourProgressNotifier.storageKey: '{"seenTours":["welcome.v1"]}',
      });
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(tourProgressProvider);
      final notifier = container.read(tourProgressProvider.notifier);
      await notifier.ensureLoaded();
      notifier.queueWelcomeTour();
      final state = container.read(tourProgressProvider);
      expect(state.welcomePending, isFalse);
      expect(state.starterEnabled, isFalse);
    });

    test(
      'başlangıç kartı kapalı (eski kullanıcı) iken görev işaretlenmez',
      () async {
        final container = ProviderContainer();
        addTearDown(container.dispose);
        container.read(tourProgressProvider);
        final notifier = container.read(tourProgressProvider.notifier);
        await notifier.ensureLoaded();
        notifier.markStarterTask(StarterTaskIds.calculator);
        expect(container.read(tourProgressProvider).starterDone, isEmpty);
      },
    );
  });

  group('buildStarterTasks', () {
    test(
      'konu testi ve deneme test geçmişinden, diğerleri kayıttan okunur',
      () {
        final tasks = buildStarterTasks(
          progress: const TourProgressState(
            isLoaded: true,
            starterEnabled: true,
            starterDone: {StarterTaskIds.calculator},
          ),
          sessions: [_session('topic_quiz')],
        );
        final done = {for (final t in tasks) t.id: t.isDone};
        expect(tasks, hasLength(5));
        expect(done['topic_quiz'], isTrue);
        expect(done['mock_exam'], isFalse);
        expect(done[StarterTaskIds.calculator], isTrue);
        expect(done[StarterTaskIds.flashcards], isFalse);
        expect(done[StarterTaskIds.mistakes], isFalse);
      },
    );
  });

  group('SpotlightTour', () {
    const definition = TourDefinition(
      id: 'test.v1',
      ctaLabel: 'Başla',
      steps: [
        TourStep(anchorId: 'test.anchor', title: 'Birinci', body: 'Gövde 1'),
        TourStep(anchorId: 'test.missing', title: 'Kayıp', body: 'Gövde 2'),
        TourStep(title: 'Son', body: 'Gövde 3'),
      ],
    );

    testWidgets('ekranda olmayan öğenin adımı atlanır, son adımda eylem '
        'düğmesi sonucu döner', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: const _TourHarness(definition: definition),
        ),
      );
      await tester.tap(find.text('Turu Aç'));
      await tester.pumpAndSettle();

      expect(find.text('Birinci'), findsOneWidget);
      expect(find.text('Atla'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('tour_next_button')));
      await tester.pumpAndSettle();

      expect(find.text('Kayıp'), findsNothing);
      expect(find.text('Son'), findsOneWidget);
      expect(find.text('Başla'), findsOneWidget);
      expect(find.text('Daha Sonra'), findsOneWidget);
      await tester.tap(find.text('Başla'));
      await tester.pumpAndSettle();

      expect(find.text('Son'), findsNothing);
      expect(find.text('Sonuç: ctaPressed'), findsOneWidget);
    });

    testWidgets('"Atla" turu kapatır', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: const _TourHarness(definition: definition),
        ),
      );
      await tester.tap(find.text('Turu Aç'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('tour_skip_button')));
      await tester.pumpAndSettle();
      expect(find.text('Birinci'), findsNothing);
      expect(find.text('Sonuç: skipped'), findsOneWidget);
    });

    testWidgets('vurgu öğenin ekrandaki yerine çizilir', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: const _TourHarness(definition: definition),
        ),
      );
      await tester.tap(find.text('Turu Aç'));
      await tester.pumpAndSettle();

      final painter = tester
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .map((w) => w.painter)
          .whereType<SpotlightPainter>()
          .single;
      final target = tester.getRect(find.text('Hedef'));
      expect(painter.hole, isNotNull);
      expect(painter.hole!.contains(target.center), isTrue);
    });

    testWidgets(
      'çok uzun hedef kartta (örn. günlük görevler) tur balonu ekrandan taşmaz ve düğmeler tıklanabilir kalır',
      (tester) async {
        tester.view.physicalSize = const Size(390, 700);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        const tallDef = TourDefinition(
          id: 'test.tall',
          steps: [
            TourStep(
              anchorId: 'test.tall_card',
              title: 'Bugünün planı hazır',
              body:
                  'Sınavınıza ve seçtiğiniz tempoya göre her gün yeni görevler '
                  'hazırlanır. Bir göreve dokunduğunuzda doğrudan başlarsınız.',
            ),
          ],
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: Builder(
              builder: (context) => Scaffold(
                body: Padding(
                  padding: const EdgeInsets.only(top: 70),
                  child: Column(
                    children: [
                      const TourAnchor(
                        id: 'test.tall_card',
                        child: SizedBox(
                          width: 340,
                          height: 540,
                          child: Text('Uzun Günlük Görevler Kartı'),
                        ),
                      ),
                      ElevatedButton(
                        onPressed: () => SpotlightTour.show(context, tallDef),
                        child: const Text('Turu Aç'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Turu Aç'));
        await tester.pumpAndSettle();

        final bubbleRect = tester.getRect(
          find.byKey(const ValueKey('tour_bubble_0')),
        );
        final nextRect = tester.getRect(
          find.byKey(const ValueKey('tour_next_button')),
        );
        expect(bubbleRect.top, greaterThanOrEqualTo(0));
        expect(bubbleRect.bottom, lessThanOrEqualTo(700));
        expect(bubbleRect.left, greaterThanOrEqualTo(0));
        expect(bubbleRect.right, lessThanOrEqualTo(390));
        expect(nextRect.bottom, lessThanOrEqualTo(700));

        await tester.tap(find.byKey(const ValueKey('tour_next_button')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('tour_bubble_0')), findsNothing);
      },
    );
  });

  group('TourLauncher', () {
    Widget page(TourDefinition definition) => ProviderScope(
      child: MaterialApp(
        theme: AppTheme.light,
        home: _AutoTourPage(definition: definition),
      ),
    );

    testWidgets('yerinde ipucu bir kez açılır ve görüldü olarak kaydedilir', (
      tester,
    ) async {
      TourLauncher.autoShowEnabled = true;
      await tester.pumpWidget(page(TourDefinitions.stats));
      await tester.pump(const Duration(milliseconds: 800));
      await tester.pumpAndSettle();

      expect(find.text('Lig yolculuğunuz'), findsOneWidget);
      await tester.tap(find.text('Anladım'));
      await tester.pumpAndSettle();
      expect(find.text('Lig yolculuğunuz'), findsNothing);

      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getString(TourProgressNotifier.storageKey),
        contains(TourIds.stats),
      );
    });

    testWidgets('aynı oturumda ikinci bir ipucu açılmaz', (tester) async {
      TourLauncher.autoShowEnabled = true;
      await tester.pumpWidget(page(TourDefinitions.stats));
      await tester.pump(const Duration(milliseconds: 800));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Anladım'));
      await tester.pumpAndSettle();

      await tester.pumpWidget(page(TourDefinitions.topicTests));
      await tester.pump(const Duration(milliseconds: 800));
      await tester.pumpAndSettle();
      expect(find.text('Önce konu anlatımı'), findsNothing);
    });

    testWidgets('test ortamında turlar varsayılan olarak kapalıdır', (
      tester,
    ) async {
      await tester.pumpWidget(page(TourDefinitions.stats));
      await tester.pump(const Duration(milliseconds: 800));
      await tester.pumpAndSettle();
      expect(find.text('Lig yolculuğunuz'), findsNothing);
    });

    testWidgets('karşılama turu kurulumdan sonra Ana Sayfa\'da açılır', (
      tester,
    ) async {
      TourLauncher.autoShowEnabled = true;
      SharedPreferences.setMockInitialValues({
        TourProgressNotifier.storageKey:
            '{"welcomePending":true,"starterEnabled":true}',
      });
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.light,
            home: const Scaffold(
              body: WelcomeTourGate(
                child: Center(
                  child: TourAnchor(
                    id: TourAnchorIds.homeDailyPlan,
                    child: SizedBox(
                      width: 200,
                      height: 120,
                      child: Text('Plan'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 800));
      await tester.pumpAndSettle();

      // Diğer öğeler bu sahnede olmadığından tek adım kalır ve son adım olur.
      expect(find.text('Bugünün planı hazır'), findsOneWidget);
      expect(find.text('İlk Testimi Çöz'), findsOneWidget);
      await tester.tap(find.text('Kendim Keşfedeyim'));
      await tester.pumpAndSettle();
      expect(find.text('Bugünün planı hazır'), findsNothing);

      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(TourProgressNotifier.storageKey)!;
      expect(raw, contains(TourIds.welcome));
      expect(raw, contains('"welcomePending":false'));
    });
  });
}

/// İlk çizimde verilen ipucu turunu deneyen sayfa (ekranların kalıbıyla aynı).
class _AutoTourPage extends ConsumerStatefulWidget {
  final TourDefinition definition;

  const _AutoTourPage({required this.definition});

  @override
  ConsumerState<_AutoTourPage> createState() => _AutoTourPageState();
}

class _AutoTourPageState extends ConsumerState<_AutoTourPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      TourLauncher.maybeShowContextual(context, ref, widget.definition);
    });
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Column(
        children: [
          SizedBox(height: 120),
          TourAnchor(
            id: TourAnchorIds.statsLeague,
            child: SizedBox(width: 200, height: 80, child: Text('Lig')),
          ),
          TourAnchor(
            id: TourAnchorIds.topicLessonCard,
            child: SizedBox(width: 200, height: 60, child: Text('Anlatım')),
          ),
        ],
      ),
    );
  }
}
