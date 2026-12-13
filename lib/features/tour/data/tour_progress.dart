import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Tanıtım turu ve "Sınavist'i keşfedin" başlangıç görevlerinin cihazdaki durumu.
///
/// Turlar yalnızca cihazda tutulur: karşılama turu kurulum ekranı bu cihazda
/// tamamlandığında kuyruğa alınır; bulut eşitlemesiyle başka cihazda giriş
/// yapan aday turu yeniden görmez.
///
/// Web/Angular karşılığı: `localStorage`'da tutulan `OnboardingTourState`.
@immutable
class TourProgressState {
  /// Kayıt diskten okundu mu? Okunmadan hiçbir tur gösterilmez.
  final bool isLoaded;

  /// Gösterilmiş (tamamlanan veya atlanan) tur kimlikleri, örn. `welcome.v1`.
  final Set<String> seenTours;

  /// Kurulum bu cihazda yeni tamamlandı; Ana Sayfa karşılama turunu açacak.
  final bool welcomePending;

  /// Başlangıç görevleri kartı bu aday için açık mı (yalnızca yeni kurulumlar).
  final bool starterEnabled;

  /// Aday kartı kapattı mı?
  final bool starterDismissed;

  /// Doğrudan işaretlenen başlangıç görevleri (bkz. `StarterTaskIds`).
  final Set<String> starterDone;

  const TourProgressState({
    this.isLoaded = false,
    this.seenTours = const {},
    this.welcomePending = false,
    this.starterEnabled = false,
    this.starterDismissed = false,
    this.starterDone = const {},
  });

  bool hasSeen(String tourId) => seenTours.contains(tourId);

  TourProgressState copyWith({
    bool? isLoaded,
    Set<String>? seenTours,
    bool? welcomePending,
    bool? starterEnabled,
    bool? starterDismissed,
    Set<String>? starterDone,
  }) {
    return TourProgressState(
      isLoaded: isLoaded ?? this.isLoaded,
      seenTours: seenTours ?? this.seenTours,
      welcomePending: welcomePending ?? this.welcomePending,
      starterEnabled: starterEnabled ?? this.starterEnabled,
      starterDismissed: starterDismissed ?? this.starterDismissed,
      starterDone: starterDone ?? this.starterDone,
    );
  }

  Map<String, dynamic> toJson() => {
    'seenTours': seenTours.toList()..sort(),
    'welcomePending': welcomePending,
    'starterEnabled': starterEnabled,
    'starterDismissed': starterDismissed,
    'starterDone': starterDone.toList()..sort(),
  };

  factory TourProgressState.fromJson(Map<String, dynamic> json) {
    Set<String> readSet(Object? raw) =>
        raw is List ? raw.map((e) => e.toString()).toSet() : <String>{};
    return TourProgressState(
      isLoaded: true,
      seenTours: readSet(json['seenTours']),
      welcomePending: (json['welcomePending'] as bool?) ?? false,
      starterEnabled: (json['starterEnabled'] as bool?) ?? false,
      starterDismissed: (json['starterDismissed'] as bool?) ?? false,
      starterDone: readSet(json['starterDone']),
    );
  }
}

/// Tanıtım turu kayıtlarını yöneten Riverpod Notifier'ı.
class TourProgressNotifier extends Notifier<TourProgressState> {
  static const String storageKey = 'sinavist_tour_progress_v1';

  Completer<void>? _loading;

  @override
  TourProgressState build() {
    _loading = Completer<void>();
    unawaited(_load());
    return const TourProgressState();
  }

  /// Kayıt okunana kadar bekler (tur göstermeden önce çağrılır).
  Future<void> ensureLoaded() => _loading?.future ?? Future.value();

  Future<void> _load() async {
    final completer = _loading;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(storageKey);
      if (!ref.mounted) return;
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          // Okuma sırasında gelen değişiklikleri (örn. kurulum bitişi) koru.
          final stored = TourProgressState.fromJson(
            Map<String, dynamic>.from(decoded),
          );
          state = stored.copyWith(
            seenTours: {...stored.seenTours, ...state.seenTours},
            welcomePending: stored.welcomePending || state.welcomePending,
            starterEnabled: stored.starterEnabled || state.starterEnabled,
            starterDismissed: stored.starterDismissed || state.starterDismissed,
            starterDone: {...stored.starterDone, ...state.starterDone},
          );
          return;
        }
      }
      state = state.copyWith(isLoaded: true);
    } catch (e) {
      debugPrint('[TourProgress] okunamadı: $e');
      if (ref.mounted) state = state.copyWith(isLoaded: true);
    } finally {
      if (completer != null && !completer.isCompleted) completer.complete();
    }
  }

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(storageKey, jsonEncode(state.toJson()));
    } catch (e) {
      debugPrint('[TourProgress] kaydedilemedi: $e');
    }
  }

  /// Zorunlu kurulum bu cihazda tamamlandığında çağrılır: karşılama turu
  /// kuyruğa girer ve başlangıç görevleri kartı açılır.
  void queueWelcomeTour() {
    if (state.hasSeen(TourIds.welcome)) return;
    state = state.copyWith(welcomePending: true, starterEnabled: true);
    unawaited(_persist());
  }

  /// Tur gösterildi (tamamlandı veya atlandı).
  void markSeen(String tourId) {
    state = state.copyWith(
      seenTours: {...state.seenTours, tourId},
      welcomePending: tourId == TourIds.welcome ? false : state.welcomePending,
    );
    unawaited(_persist());
  }

  /// Başlangıç görevlerinden birini tamamlandı olarak işaretler.
  void markStarterTask(String taskId) {
    if (!state.starterEnabled || state.starterDone.contains(taskId)) return;
    state = state.copyWith(starterDone: {...state.starterDone, taskId});
    unawaited(_persist());
  }

  /// Başlangıç görevleri kartını kalıcı olarak kapatır.
  void dismissStarter() {
    state = state.copyWith(starterDismissed: true);
    unawaited(_persist());
  }
}

final tourProgressProvider =
    NotifierProvider<TourProgressNotifier, TourProgressState>(
      TourProgressNotifier.new,
    );

/// Tur kimlikleri. Bir turun içeriği köklü biçimde değişirse sürüm artırılır
/// (`.v2`); böylece yalnızca o tur yeniden gösterilir.
abstract final class TourIds {
  static const String welcome = 'welcome.v1';
  static const String quiz = 'quiz.v1';
  static const String flashcards = 'flashcards.v1';
  static const String stats = 'stats.v1';
  static const String topicTests = 'topic_tests.v1';
}

/// Başlangıç görevleri kartındaki doğrudan işaretlenen görevler.
abstract final class StarterTaskIds {
  static const String flashcards = 'flashcards';
  static const String mistakes = 'mistakes';
  static const String calculator = 'calculator';
}
