import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sinavist/features/planner/data/models/study_task.dart';
import 'package:sinavist/features/planner/data/study_planner_notifier.dart';
import 'package:sinavist/features/planner/presentation/study_task_launcher.dart';
import 'package:sinavist/features/tour/data/tour_progress.dart';
import 'package:sinavist/features/tour/presentation/tour_definitions.dart';
import 'package:sinavist/features/tour/presentation/tour_launcher.dart';
import 'package:sinavist/features/tour/presentation/tour_models.dart';

/// Ana Sayfa'yı saran ve kurulum sonrası karşılama turunu bir kez açan kapı.
///
/// Web/Angular karşılığı: `HomeComponent.ngAfterViewInit` içinde tur servisini
/// tetikleyen direktif.
class WelcomeTourGate extends ConsumerStatefulWidget {
  final Widget child;

  const WelcomeTourGate({super.key, required this.child});

  @override
  ConsumerState<WelcomeTourGate> createState() => _WelcomeTourGateState();
}

class _WelcomeTourGateState extends ConsumerState<WelcomeTourGate> {
  bool _attempting = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _tryShow());
  }

  Future<void> _tryShow() async {
    if (_attempting || !mounted) return;
    _attempting = true;
    try {
      final outcome = await TourLauncher.maybeShowWelcome(
        context,
        ref,
        TourDefinitions.welcome,
      );
      if (outcome == TourOutcome.ctaPressed && mounted) {
        await startFirstStudyTask(context, ref);
      }
    } finally {
      _attempting = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<bool>(
      tourProgressProvider.select((s) => s.isLoaded && s.welcomePending),
      (previous, next) {
        if (next && previous != true) {
          WidgetsBinding.instance.addPostFrameCallback((_) => _tryShow());
        }
      },
    );
    return widget.child;
  }
}

/// "İlk Testimi Çöz": bugünkü plandaki ilk tamamlanmamış test görevini açar;
/// yoksa ilk tamamlanmamış görevi, o da yoksa Dersler sekmesini.
Future<void> startFirstStudyTask(BuildContext context, WidgetRef ref) async {
  final tasks = ref.read(studyPlannerProvider).tasks;
  StudyTask? target;
  for (final task in tasks) {
    if (!task.isCompleted && task.actionType == StudyTaskActionType.quiz) {
      target = task;
      break;
    }
  }
  target ??= tasks.where((t) => !t.isCompleted).firstOrNull;
  if (!context.mounted) return;
  if (target != null) {
    unawaited(StudyTaskLauncher.launch(context, ref, target));
  } else {
    GoRouter.maybeOf(context)?.go('/lessons');
  }
}

/// Profil'den "Tanıtım Turunu Tekrar İzle": Ana Sayfa'ya dönüp turu yeniden açar.
Future<void> replayWelcomeTour(BuildContext context, WidgetRef ref) async {
  final router = GoRouter.maybeOf(context);
  if (router != null) {
    router.go('/');
    // Sekme geçişi ve Ana Sayfa'nın çizimi bitsin.
    await Future<void>.delayed(const Duration(milliseconds: 450));
  }
  if (!context.mounted) return;
  final outcome = await TourLauncher.replay(context, TourDefinitions.welcome);
  if (outcome == TourOutcome.ctaPressed && context.mounted) {
    await startFirstStudyTask(context, ref);
  }
}
