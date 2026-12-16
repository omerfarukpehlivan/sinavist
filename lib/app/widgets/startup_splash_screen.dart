import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sinavist/app/theme.dart';
import 'package:sinavist/core/config/supabase_config.dart';
import 'package:sinavist/core/services/ad_service.dart';
import 'package:sinavist/core/services/local_storage_service.dart';
import 'package:sinavist/core/services/notification_service.dart';
import 'package:sinavist/core/services/purchase_service.dart';
import 'package:sinavist/features/flashcards/data/flashcard_review_repository.dart';
import 'package:sinavist/features/mistakes/data/mistake_repository.dart';
import 'package:sinavist/features/planner/data/models/planner_sync_snapshot.dart';
import 'package:sinavist/features/planner/data/models/study_task.dart';
import 'package:sinavist/features/planner/data/study_planner_notifier.dart';
import 'package:sinavist/features/profile/data/user_preferences_notifier.dart';
import 'package:sinavist/shared/widgets/tugrul_avatar.dart';

/// Uygulama açılışında gerçek başlatma adımlarını çalıştırırken
/// maskotları sırayla döndüren yükleme ekranını gösteren kök sarmalayıcı.
///
/// Angular/Web karşılığı: Uygulama önyükleme (`APP_INITIALIZER`) sırasında
/// gösterilen animasyonlu splash bileşeni.
class KadroAppBootstrap extends StatefulWidget {
  /// Gerçek uygulamayı başlatan yükleyici (testlerde override edilebilir).
  final Future<List<dynamic>> Function({
    required void Function(double progress, String status) onProgress,
  })?
  bootstrapLoader;

  /// Testlerde açılış geçişini hızlandırmak için asgari gösterim süresi.
  final Duration minSplashDuration;

  /// Maskotların sırayla değişme aralığı.
  final Duration mascotCycleInterval;

  /// Yükleme tamamlandığında gösterilecek ana uygulama ağacı.
  final Widget Function(List<dynamic> overrides)? appBuilder;

  const KadroAppBootstrap({
    super.key,
    this.bootstrapLoader,
    this.minSplashDuration = const Duration(milliseconds: 1800),
    this.mascotCycleInterval = const Duration(milliseconds: 420),
    this.appBuilder,
  });

  @override
  State<KadroAppBootstrap> createState() => _KadroAppBootstrapState();
}

class _KadroAppBootstrapState extends State<KadroAppBootstrap> {
  double _progress = 0.12;
  String _statusText = 'Sınavist hazırlanıyor...';
  bool _isReady = false;
  List<dynamic> _overrides = const [];

  @override
  void initState() {
    super.initState();
    _runBootstrap();
  }

  Future<void> _runBootstrap() async {
    final stopwatch = Stopwatch()..start();

    void updateProgress(double value, String status) {
      if (!mounted) return;
      setState(() {
        _progress = value.clamp(0.0, 1.0);
        _statusText = status;
      });
    }

    final overrides = await (widget.bootstrapLoader ?? _defaultBootstrap)(
      onProgress: updateProgress,
    );

    final remaining = widget.minSplashDuration - stopwatch.elapsed;
    if (remaining > Duration.zero) {
      await Future<void>.delayed(remaining);
    }

    if (!mounted) return;
    setState(() {
      _progress = 1.0;
      _statusText = 'Hazır!';
      _overrides = overrides;
      _isReady = true;
    });
  }

  static Future<List<dynamic>> _defaultBootstrap({
    required void Function(double progress, String status) onProgress,
  }) async {
    onProgress(0.20, 'Bağlantı başlatılıyor...');
    await SupabaseConfig.initializeSafely();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      Future.wait([
        PurchaseService.initializeSafely(),
        AdService.initializeSafely(),
        NotificationService.initializeSafely(),
      ]);
    });

    final hasSupabaseSession =
        !SupabaseConfig.isReady ||
        SupabaseConfig.clientOrNull?.auth.currentUser != null;

    final storage = LocalStorageService();
    UserPreferencesState? savedPrefs;
    int? savedCycleDay;
    int? savedMaxDay;
    List<StudyTask>? savedDayTasks;
    PlannerSyncSnapshot? savedSnapshot;

    if (hasSupabaseSession) {
      onProgress(0.55, 'Çalışma profiliniz ve planınız yükleniyor...');
      final currentUser = SupabaseConfig.clientOrNull?.auth.currentUser;
      final accountKey = (currentUser?.email ?? currentUser?.id)
          ?.trim()
          .toLowerCase();
      final prefsFuture = storage.loadUserPreferences();
      final cycleDayFuture = storage.loadPlannerCycleDay();
      final maxDayFuture = storage.loadPlannerMaxUnlockedDay();
      final accountSnapshotFuture = accountKey != null
          ? storage.loadPlannerSnapshot(accountKey: accountKey)
          : Future<PlannerSyncSnapshot?>.value(null);
      final globalSnapshotFuture = storage.loadPlannerSnapshot();

      await Future.wait([
        prefsFuture,
        cycleDayFuture,
        maxDayFuture,
        accountSnapshotFuture,
        globalSnapshotFuture,
      ]);

      savedPrefs = await prefsFuture;
      savedCycleDay = await cycleDayFuture;
      savedMaxDay = await maxDayFuture;
      final accountSnap = await accountSnapshotFuture;
      final globalSnap = await globalSnapshotFuture;
      savedSnapshot = (accountSnap != null && !accountSnap.isEmptyProgress)
          ? accountSnap
          : globalSnap;

      onProgress(0.85, 'Soru ve tekrar havuzu hazırlanıyor...');
      final targetDayForTasks =
          savedSnapshot?.cycleDay ?? savedCycleDay;
      final dayTasksFuture = targetDayForTasks != null
          ? storage.loadPlannerDayTasks(targetDayForTasks)
          : storage.loadStudyTasks();
      final activeScope =
          savedSnapshot?.examScope ??
          savedPrefs?.examSelection.scopeKey ??
          'lisans_gk';
      try {
        await Future.wait([
          const MistakeRepository().loadFromStorage(),
          const FlashcardReviewRepository().loadFromStorage(activeScope),
        ]).timeout(const Duration(seconds: 2));
      } catch (e) {
        debugPrint('Başlangıç önbellek yükleme fallback: $e');
      }
      savedDayTasks = await dayTasksFuture;
    }

    StudyPlannerState? initialPlannerState;
    if ((savedDayTasks != null && savedDayTasks.isNotEmpty) ||
        (savedSnapshot != null && !savedSnapshot.isEmptyProgress)) {
      final hasSnap = savedSnapshot != null && !savedSnapshot.isEmptyProgress;
      final effectiveDay = hasSnap
          ? savedSnapshot.cycleDay
          : (savedCycleDay ?? 1);
      final effectiveMax = hasSnap
          ? savedSnapshot.maxUnlockedDay
          : (savedMaxDay ?? effectiveDay);
      final snapTasks = hasSnap ? savedSnapshot.tasksByDay[effectiveDay] : null;
      final rawTasks = (snapTasks != null && snapTasks.isNotEmpty)
          ? snapTasks
          : (savedDayTasks ?? const <StudyTask>[]);
      final tasks = PlannerSyncSnapshot.dedupeDayTasks(rawTasks);
      final parsedLastDate = savedSnapshot?.lastPlannedDate != null
          ? DateTime.tryParse(savedSnapshot!.lastPlannedDate!)
          : null;
      initialPlannerState = StudyPlannerState(
        tasks: tasks,
        cycleDay: effectiveDay,
        maxUnlockedDay: effectiveMax,
        examScope: savedSnapshot?.examScope ?? 'lisans_gk',
        lastPlannedDate: parsedLastDate,
        isSprintModeActive: savedSnapshot?.isSprintModeActive ?? false,
        weeklyStudyDays:
            savedSnapshot?.weeklyStudyDays ?? const [1, 2, 3, 4, 5, 6, 7],
      );
    }

    onProgress(0.95, 'Arayüz hazırlanıyor...');

    return [
      if (savedPrefs != null)
        initialUserPreferencesProvider.overrideWithValue(savedPrefs),
      if (savedCycleDay != null)
        initialPlannerCycleDayProvider.overrideWithValue(savedCycleDay),
      if (initialPlannerState != null)
        initialPlannerStateProvider.overrideWithValue(initialPlannerState),
    ];
  }

  @override
  Widget build(BuildContext context) {
    if (_isReady) {
      return widget.appBuilder?.call(_overrides) ??
          ProviderScope(
            overrides: _overrides.cast(),
            child: const SizedBox.shrink(),
          );
    }

    return MaterialApp(
      title: 'Sınavist',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.system,
      home: StartupSplashScreen(
        progress: _progress,
        statusText: _statusText,
        cycleInterval: widget.mascotCycleInterval,
      ),
    );
  }
}

/// Açılış yüklemesi sırasında yeni editoryal Tuğrul maskotlarını sırayla
/// göstererek ilerleme çubuğunu sunan animasyonlu açılış ekranı.
class StartupSplashScreen extends StatefulWidget {
  /// `0.0` ile `1.0` arası yükleme ilerleme değeri.
  final double progress;

  /// Geçerli yükleme adımını açıklayan kısa durum metni.
  final String statusText;

  /// Maskotların sırayla değişme süresi.
  final Duration cycleInterval;

  /// Gösterilecek maskot sırası (varsayılan: tüm 12 editoryal Tuğrul modu).
  final List<TugrulMood> moods;

  /// `true` ise ilerleme çubuğu belirsiz (sürekli akan) çizilir; ne kadar
  /// süreceği bilinmeyen bulut senkronu için kullanılır.
  final bool indeterminate;

  /// Durum metninin altında gösterilen isteğe bağlı açıklama.
  final String? detailText;

  const StartupSplashScreen({
    super.key,
    required this.progress,
    required this.statusText,
    this.cycleInterval = const Duration(milliseconds: 420),
    this.moods = TugrulMood.values,
    this.indeterminate = false,
    this.detailText,
  });

  @override
  State<StartupSplashScreen> createState() => _StartupSplashScreenState();
}

class _StartupSplashScreenState extends State<StartupSplashScreen> {
  Timer? _timer;
  int _moodIndex = 0;

  @override
  void initState() {
    super.initState();
    if (widget.moods.length > 1) {
      _timer = Timer.periodic(widget.cycleInterval, (_) {
        if (!mounted) return;
        setState(() {
          _moodIndex = (_moodIndex + 1) % widget.moods.length;
        });
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    for (final mood in widget.moods) {
      precacheImage(AssetImage(mood.assetPath), context).catchError((_) {});
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Sistem açılış ekranıyla aynı koyu zemin: her iki temada koyu tema renkleri.
    final theme = AppTheme.dark;
    final colorScheme = theme.colorScheme;
    final activeMood = widget.moods.isEmpty
        ? TugrulMood.coach
        : widget.moods[_moodIndex % widget.moods.length];
    final clampedProgress = widget.progress.clamp(0.0, 1.0);

    const avatarSize = 112.0;
    const gap = 24.0;

    final avatar = AnimatedSwitcher(
      duration: const Duration(milliseconds: 240),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) {
        return FadeTransition(
          opacity: animation,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.92, end: 1.0).animate(animation),
            child: child,
          ),
        );
      },
      child: TugrulAvatar(
        key: ValueKey<TugrulMood>(activeMood),
        mood: activeMood,
        size: avatarSize,
        ringWidth: 3,
      ),
    );

    return Theme(
      data: theme,
      child: Scaffold(
        backgroundColor: AppTheme.splashBackground,
        // Maskot ekranın TAM ORTASINDA durur: sistem açılış ekranındaki
        // (flutter_native_splash) maskotla aynı konum ve boyut; metinler altına dizilir.
        body: LayoutBuilder(
          builder: (context, constraints) {
            return Stack(
              children: [
                Center(child: avatar),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  top: constraints.maxHeight / 2 + avatarSize / 2 + gap,
                  child: SingleChildScrollView(
                    physics: const NeverScrollableScrollPhysics(),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 360),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 28),
                          child: Column(
                            children: [
                              Text(
                                'Sınavist',
                                style: theme.textTheme.headlineMedium?.copyWith(
                                  color: colorScheme.onSurface,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Sınavın uzmanı ol.',
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 28),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(999),
                                child: TweenAnimationBuilder<double>(
                                  tween: Tween<double>(
                                    begin: 0,
                                    end: clampedProgress,
                                  ),
                                  duration: const Duration(milliseconds: 260),
                                  curve: Curves.easeOutCubic,
                                  builder: (context, value, _) {
                                    return LinearProgressIndicator(
                                      value: widget.indeterminate
                                          ? null
                                          : value,
                                      minHeight: 8,
                                      backgroundColor:
                                          colorScheme.surfaceContainerHighest,
                                      valueColor: AlwaysStoppedAnimation<Color>(
                                        colorScheme.primary,
                                      ),
                                    );
                                  },
                                ),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                widget.statusText,
                                textAlign: TextAlign.center,
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                              if (widget.detailText != null) ...[
                                const SizedBox(height: 6),
                                Text(
                                  widget.detailText!,
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
