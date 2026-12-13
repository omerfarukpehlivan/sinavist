import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sinavist/core/config/supabase_config.dart';
import 'package:sinavist/features/tour/data/tour_progress.dart';
import 'package:sinavist/features/tour/presentation/spotlight_tour.dart';
import 'package:sinavist/features/tour/presentation/tour_anchor.dart';
import 'package:sinavist/features/tour/presentation/tour_models.dart';

/// Turların ne zaman açılacağına karar veren tek kapı.
///
/// Kurallar:
/// - Aynı anda tek tur açılır.
/// - Bir uygulama oturumunda en fazla bir yerinde ipucu turu açılır
///   (karşılama turu bu sınıra dahil değildir).
/// - Ekranın üstünde başka bir pencere/rota varsa tur açılmaz; bir sonraki
///   ziyarette yeniden denenir.
/// - Görülen tur bir daha kendiliğinden açılmaz.
///
/// Web/Angular karşılığı: `TourCoordinatorService` (singleton).
abstract final class TourLauncher {
  static bool _isShowing = false;
  static bool _contextualShownThisSession = false;

  /// Turlar kendiliğinden açılsın mı? Test ortamında (`FLUTTER_TEST`)
  /// kapalıdır; aksi halde mevcut ekran testlerinin üstüne tur katmanı biner.
  /// Tur testleri bunu `true` yapar.
  static bool autoShowEnabled = !SupabaseConfig.isFlutterTest;

  /// Test izolasyonu için oturum sayaçlarını sıfırlar.
  @visibleForTesting
  static void resetSession() {
    _isShowing = false;
    _contextualShownThisSession = false;
    autoShowEnabled = !SupabaseConfig.isFlutterTest;
  }

  /// Sayfa ekranda ve üstünde başka rota yokken `true`.
  static bool _canShowOn(BuildContext context) {
    if (!context.mounted) return false;
    if (!TickerMode.valuesOf(context).enabled) return false;
    final route = ModalRoute.of(context);
    return route == null || route.isCurrent;
  }

  static bool _hasAnyVisibleStep(TourDefinition definition) {
    return definition.steps.any(
      (s) =>
          s.anchorId == null ||
          TourAnchorRegistry.contextFor(s.anchorId!) != null,
    );
  }

  /// Turu kayıt kurallarını gözetmeden açar (Profil'den "tekrar izle").
  static Future<TourOutcome?> replay(
    BuildContext context,
    TourDefinition definition,
  ) async {
    if (_isShowing) return null;
    _isShowing = true;
    try {
      return await SpotlightTour.show(context, definition);
    } finally {
      _isShowing = false;
    }
  }

  /// Kuyrukta bekleyen karşılama turunu açar.
  static Future<TourOutcome?> maybeShowWelcome(
    BuildContext context,
    WidgetRef ref,
    TourDefinition definition, {
    Duration settleDelay = const Duration(milliseconds: 700),
  }) async {
    if (!autoShowEnabled) return null;
    final notifier = ref.read(tourProgressProvider.notifier);
    await notifier.ensureLoaded();
    if (!context.mounted) return null;
    final progress = ref.read(tourProgressProvider);
    if (!progress.welcomePending || progress.hasSeen(definition.id)) {
      return null;
    }
    return _showIfFree(
      context,
      ref,
      definition,
      settleDelay: settleDelay,
      countsAsContextual: false,
    );
  }

  /// Bir ekranın ilk ziyaretinde, daha önce görülmediyse ipucu turunu açar.
  static Future<TourOutcome?> maybeShowContextual(
    BuildContext context,
    WidgetRef ref,
    TourDefinition definition, {
    Duration settleDelay = const Duration(milliseconds: 700),
  }) async {
    if (_contextualShownThisSession || !autoShowEnabled) return null;
    final notifier = ref.read(tourProgressProvider.notifier);
    await notifier.ensureLoaded();
    if (!context.mounted) return null;
    final progress = ref.read(tourProgressProvider);
    if (progress.hasSeen(definition.id)) return null;
    // Karşılama turu henüz bekliyorsa önce o açılmalı.
    if (progress.welcomePending) return null;
    return _showIfFree(
      context,
      ref,
      definition,
      settleDelay: settleDelay,
      countsAsContextual: true,
    );
  }

  static Future<TourOutcome?> _showIfFree(
    BuildContext context,
    WidgetRef ref,
    TourDefinition definition, {
    required Duration settleDelay,
    required bool countsAsContextual,
  }) async {
    if (_isShowing || !autoShowEnabled) return null;
    _isShowing = true;
    try {
      // Sayfa geçiş animasyonu ve ilk çizimler bitsin; bu arada açılan
      // pencereler (rozet kutlaması vb.) varsa tur ertelenir.
      if (settleDelay > Duration.zero) await Future<void>.delayed(settleDelay);
      if (!context.mounted || !_canShowOn(context)) return null;
      if (countsAsContextual && _contextualShownThisSession) return null;
      // Vurgulanacak öğelerin hiçbiri ekranda yoksa (boş durum vb.) tur
      // "görüldü" sayılmaz; öğe ilk göründüğü ziyarette yeniden denenir.
      if (!_hasAnyVisibleStep(definition)) return null;

      // Gösterildiği anda "görüldü" sayılır: uygulama tur sırasında
      // kapansa bile aynı tur bir daha kendiliğinden açılmaz.
      ref.read(tourProgressProvider.notifier).markSeen(definition.id);
      if (countsAsContextual) _contextualShownThisSession = true;
      return await SpotlightTour.show(context, definition);
    } finally {
      _isShowing = false;
    }
  }
}
