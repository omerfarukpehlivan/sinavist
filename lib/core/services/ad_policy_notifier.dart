import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sinavist/core/config/app_config_service.dart';
import 'package:sinavist/core/config/app_remote_config.dart';
import 'package:sinavist/core/services/ad_policy.dart';
import 'package:sinavist/core/services/ad_service.dart';
import 'package:sinavist/core/services/local_storage_service.dart';
import 'package:sinavist/core/utils/uuid_v4.dart';
import 'package:sinavist/features/profile/data/user_preferences_notifier.dart';
import 'package:sinavist/features/stats/data/cloud_sync_repository.dart';
import 'package:sinavist/features/stats/data/models/sync_bundle.dart';
import 'package:sinavist/features/stats/data/study_stats_notifier.dart';

/// Kademeli reklam politikası (`TASK-193`) istemci durumu.
///
/// Sunucu yapılandırması ([config]), kullanıcı reklam sayaçları ([adState]),
/// cihaz yüksek su işareti ([deviceWatermark]) ve tek seferlik balayı bitiş
/// uyarısı bayrağını ([warmupNoticeSeen]) bir arada tutar.
///
/// Angular/Web Karşılığı: NgRx/Signals tabanlı `AdPolicyStore`.
class AdPolicyState {
  final AdPolicyConfig config;
  final UserAdState adState;
  final DeviceAdWatermark deviceWatermark;
  final bool warmupNoticeSeen;
  final AdPolicyLastQuiz? lastCompletedQuiz;

  const AdPolicyState({
    this.config = AdPolicyConfig.defaults,
    this.adState = UserAdState.empty,
    this.deviceWatermark = DeviceAdWatermark.empty,
    this.warmupNoticeSeen = false,
    this.lastCompletedQuiz,
  });

  AdPolicyState copyWith({
    AdPolicyConfig? config,
    UserAdState? adState,
    DeviceAdWatermark? deviceWatermark,
    bool? warmupNoticeSeen,
    AdPolicyLastQuiz? lastCompletedQuiz,
    bool clearLastCompletedQuiz = false,
  }) => AdPolicyState(
    config: config ?? this.config,
    adState: adState ?? this.adState,
    deviceWatermark: deviceWatermark ?? this.deviceWatermark,
    warmupNoticeSeen: warmupNoticeSeen ?? this.warmupNoticeSeen,
    lastCompletedQuiz: clearLastCompletedQuiz
        ? null
        : (lastCompletedQuiz ?? this.lastCompletedQuiz),
  );
}

/// Kademeli reklam politikasını yöneten Riverpod Notifier'ı (`TASK-193`).
///
/// - `get_sync_bundle` ve RPC yanıtlarından gelen `ad_state` / `ad_policy`
///   verilerini uygular.
/// - Cihaz yüksek su işaretini (`sinavist_device_ad_state`) monotonik korur (§8.4).
/// - Hoş geldin hediyesi (`claim_welcome_gift`), ödüllü reklam (`claim_ad_reward`)
///   ve geçiş reklamı kaydı (`record_interstitial`) işlemlerini sunucuya
///   `SyncOutbox` üzerinden gönderir; çevrimdışıyken iyimser olarak yerelde
///   uygular, sunucu `ok: false` dönerse sunucunun `daily_free_limit` değerini
///   otorite olarak yazar.
class AdPolicyNotifier extends Notifier<AdPolicyState> {
  final LocalStorageService _storage = LocalStorageService();
  final CloudSyncRepository _cloudSync = const CloudSyncRepository();
  bool _hasExternalStateUpdate = false;

  @override
  AdPolicyState build() {
    _hasExternalStateUpdate = false;
    ref.listen<AsyncValue<AppRemoteConfig>>(appRemoteConfigProvider, (_, next) {
      final remotePolicy = next.asData?.value.adPolicy;
      if (remotePolicy != null) {
        applyRemoteAdPolicy(remotePolicy);
      }
    });
    unawaited(_loadFromStorage());
    return const AdPolicyState();
  }

  /// Türkiye gününü (`Europe/Istanbul`, sabit UTC+3) `YYYY-MM-DD` olarak döner.
  static String turkeyTodayYmd([DateTime? now]) {
    final tr = (now ?? DateTime.now()).toUtc().add(const Duration(hours: 3));
    final y = tr.year.toString().padLeft(4, '0');
    final m = tr.month.toString().padLeft(2, '0');
    final d = tr.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static String get _platformWireName {
    if (kIsWeb) return 'web';
    if (Platform.isIOS) return 'ios';
    return 'android';
  }

  Future<void> _loadFromStorage() async {
    final results = await Future.wait<Object?>([
      _storage.loadAdPolicyConfig(),
      _storage.loadUserAdState(),
      _storage.loadDeviceAdWatermark(),
      _storage.loadWarmupNoticeSeen(),
    ]);
    if (!ref.mounted) return;
    final config = results[0] as AdPolicyConfig;
    final userAd = results[1] as UserAdState;
    final storedWatermark = results[2] as DeviceAdWatermark;
    final noticeSeen = results[3] as bool;

    if (_hasExternalStateUpdate) {
      // Açılış paketi veya RPC bu arada geldiyse yalnızca cihaz yüksek su
      // işaretini ve yerel bildirim bayrağını birleştir; yeni durumu ezme.
      final mergedWatermark = storedWatermark.absorb(state.adState);
      state = state.copyWith(
        deviceWatermark: mergedWatermark,
        warmupNoticeSeen: state.warmupNoticeSeen || noticeSeen,
      );
    } else {
      final remotePolicy = ref
          .read(appRemoteConfigProvider)
          .asData
          ?.value
          .adPolicy;
      final effectiveConfig = remotePolicy != null
          ? AdPolicyConfig.fromJson(remotePolicy)
          : config;
      if (remotePolicy != null) {
        unawaited(_storage.saveAdPolicyConfig(effectiveConfig));
      }
      final watermark = storedWatermark.absorb(userAd);
      state = state.copyWith(
        config: effectiveConfig,
        adState: userAd,
        deviceWatermark: watermark,
        warmupNoticeSeen: state.warmupNoticeSeen || noticeSeen,
      );
      if (remotePolicy != null) {
        final today = turkeyTodayYmd();
        final serverLimit = userAd.computeTodayFreeLimit(
          today,
          effectiveConfig,
        );
        ref
            .read(userPreferencesProvider.notifier)
            .applyServerDailyFreeLimit(serverLimit, todayYmd: today);
      }
    }
    _maybePreloadInterstitial();
  }

  /// `app_config.ad_policy` uzaktan yapılandırmasını (misafir kullanıcılar dahil) uygular.
  void applyRemoteAdPolicy(Map<String, dynamic> adPolicyJson) {
    _hasExternalStateUpdate = true;
    final nextConfig = AdPolicyConfig.fromJson(adPolicyJson);
    unawaited(_storage.saveAdPolicyConfig(nextConfig));
    state = state.copyWith(config: nextConfig);

    final today = turkeyTodayYmd();
    final updatedLimit = state.adState.computeTodayFreeLimit(today, nextConfig);
    ref
        .read(userPreferencesProvider.notifier)
        .applyServerDailyFreeLimit(updatedLimit, todayYmd: today);
    _maybePreloadInterstitial();
  }

  /// `get_sync_bundle` açılış paketindeki `ad_policy` ve `ad_state` alanlarını uygular.
  void applyFromSyncBundle(SyncBundle bundle) {
    _hasExternalStateUpdate = true;
    var nextConfig = state.config;
    if (bundle.adPolicy != null) {
      nextConfig = AdPolicyConfig.fromJson(bundle.adPolicy);
      unawaited(_storage.saveAdPolicyConfig(nextConfig));
    }

    var nextAdState = state.adState;
    var nextWatermark = state.deviceWatermark;
    if (bundle.adState != null) {
      nextAdState = UserAdState.fromJson(bundle.adState);
      nextWatermark = nextWatermark.absorb(nextAdState);
      unawaited(_storage.saveUserAdState(nextAdState));
      unawaited(_storage.saveDeviceAdWatermark(nextWatermark));
    }

    state = state.copyWith(
      config: nextConfig,
      adState: nextAdState,
      deviceWatermark: nextWatermark,
    );

    if (bundle.adState != null) {
      final today = turkeyTodayYmd();
      final serverLimit = nextAdState.computeTodayFreeLimit(today, nextConfig);
      ref
          .read(userPreferencesProvider.notifier)
          .applyServerDailyFreeLimit(serverLimit, todayYmd: today);
    }
    _maybePreloadInterstitial();
  }

  /// Sunucu RPC yanıtından (`record_quiz_result`, `claim_*`, `record_interstitial`)
  /// dönen `ad_state` ve isteğe bağlı `daily_free_limit` alanlarını uygular.
  void applyServerResponse({
    int? dailyFreeLimit,
    Map<String, dynamic>? adStateJson,
  }) {
    _hasExternalStateUpdate = true;
    var nextAdState = state.adState;
    var nextWatermark = state.deviceWatermark;
    if (adStateJson != null) {
      nextAdState = UserAdState.fromJson(adStateJson);
      nextWatermark = nextWatermark.absorb(nextAdState);
      unawaited(_storage.saveUserAdState(nextAdState));
      unawaited(_storage.saveDeviceAdWatermark(nextWatermark));
      state = state.copyWith(
        adState: nextAdState,
        deviceWatermark: nextWatermark,
      );
    }

    if (dailyFreeLimit != null) {
      ref
          .read(userPreferencesProvider.notifier)
          .applyServerDailyFreeLimit(
            dailyFreeLimit,
            todayYmd: turkeyTodayYmd(),
          );
    }
    _maybePreloadInterstitial();
  }

  /// Test tamamlandığında yerel reklam sayaçlarını anında günceller (misafir ve
  /// çevrimdışı mod için); sunucu yanıtı gelince [applyServerResponse] otorite olur.
  void recordQuizCompletedLocally({
    required int answered,
    required int correct,
    required String? quizKind,
    DateTime? now,
  }) {
    _hasExternalStateUpdate = true;
    final today = turkeyTodayYmd(now);
    final updated = state.adState.recordQuizLocally(
      todayYmd: today,
      answered: answered,
      quizKind: quizKind,
      config: state.config,
    );
    final watermark = state.deviceWatermark.absorb(updated);
    final lastQuiz = quizKind == null
        ? null
        : AdPolicyLastQuiz(
            kind: quizKind,
            answered: answered,
            correct: correct,
          );

    state = state.copyWith(
      adState: updated,
      deviceWatermark: watermark,
      lastCompletedQuiz: lastQuiz,
      clearLastCompletedQuiz: lastQuiz == null,
    );
    unawaited(_storage.saveUserAdState(updated));
    unawaited(_storage.saveDeviceAdWatermark(watermark));
    _maybePreloadInterstitial();
  }

  /// Mevcut kullanıcı durumu için [resolveAdPolicy] kararını hesaplar.
  AdPolicyDecision evaluate({
    required bool isPro,
    required int dailySolved,
    required int dailyFreeLimit,
    AdPolicyLastQuiz? lastQuiz,
    DateTime? now,
  }) {
    final nowUtc = (now ?? DateTime.now()).toUtc();
    final today = turkeyTodayYmd(nowUtc);
    final input = state.adState.toPolicyInput(
      isPro: isPro,
      todayYmd: today,
      nowUtc: nowUtc,
      dailySolved: dailySolved,
      dailyFreeLimit: dailyFreeLimit,
      deviceWatermark: state.deviceWatermark,
      lastQuiz: lastQuiz ?? state.lastCompletedQuiz,
    );
    return resolveAdPolicy(input, state.config);
  }

  /// Balayı hoş geldin hediyesini (+20 soru, reklamsız) talep eder.
  ///
  /// Çevrimdışıysa yerelde iyimser olarak uygular ve `claim_welcome_gift` RPC'sini
  /// `SyncOutbox` kuyruğuna bırakır; çevrimiçiyse sunucunun `daily_free_limit`
  /// değeri geçerlidir (`ok: false` ise yerel iyimser artış geri çekilir).
  Future<bool> claimWelcomeGift() async {
    final today = turkeyTodayYmd();
    final current = state.adState.normalizedForDay(today);
    final nextCount = current.welcomeGiftCount + 1;
    final optimistic = current.copyWith(
      welcomeGiftCount: nextCount,
      welcomeGiftClaimed: nextCount >= state.config.welcomeGiftDailyCap,
    );
    final optimisticLimit = optimistic.computeTodayFreeLimit(
      today,
      state.config,
    );

    state = state.copyWith(adState: optimistic);
    unawaited(_storage.saveUserAdState(optimistic));
    ref
        .read(userPreferencesProvider.notifier)
        .applyServerDailyFreeLimit(optimisticLimit, todayYmd: today);
    ref
        .read(studyStatsProvider.notifier)
        .clampDailySolvedForQuotaGrant(
          newDailyFreeLimit: optimisticLimit,
          grantedAmount: state.config.welcomeGiftAmount,
        );

    final response = await _cloudSync.claimWelcomeGift(
      eventId: generateUuidV4(),
      platform: _platformWireName,
    );
    if (!ref.mounted) return true;
    if (response == null) return true; // misafir veya çevrimdışı (kuyrukta)

    final serverLimit = (response['daily_free_limit'] as num?)?.toInt();
    final serverAdState = response['ad_state'] is Map
        ? Map<String, dynamic>.from(response['ad_state'] as Map)
        : null;
    applyServerResponse(
      dailyFreeLimit: serverLimit,
      adStateJson: serverAdState,
    );
    if (response['ok'] == true && serverLimit != null) {
      ref
          .read(studyStatsProvider.notifier)
          .clampDailySolvedForQuotaGrant(
            newDailyFreeLimit: serverLimit,
            grantedAmount: state.config.welcomeGiftAmount,
          );
    }
    return response['ok'] == true;
  }

  /// Ödüllü reklam izlendikten sonra ek +20 soru hakkını sunucudan talep eder.
  ///
  /// Çevrimdışıysa yerelde iyimser olarak uygular ve `claim_ad_reward` RPC'sini
  /// `SyncOutbox` kuyruğuna bırakır; sunucu `ok: false` dönerse sunucu limiti
  /// geçerli olur.
  Future<bool> claimAdReward() async {
    final nowUtc = DateTime.now().toUtc();
    final today = turkeyTodayYmd(nowUtc);
    final current = state.adState.normalizedForDay(today);
    final optimistic = current.copyWith(
      rewardedToday: current.rewardedToday + 1,
      lastRewardedAt: nowUtc,
    );
    final optimisticLimit = optimistic.computeTodayFreeLimit(
      today,
      state.config,
    );

    state = state.copyWith(adState: optimistic);
    unawaited(_storage.saveUserAdState(optimistic));
    ref
        .read(userPreferencesProvider.notifier)
        .applyServerDailyFreeLimit(optimisticLimit, todayYmd: today);
    ref
        .read(studyStatsProvider.notifier)
        .clampDailySolvedForQuotaGrant(
          newDailyFreeLimit: optimisticLimit,
          grantedAmount: state.config.rewardAmount,
        );

    final response = await _cloudSync.claimAdReward(
      eventId: generateUuidV4(),
      platform: _platformWireName,
    );
    if (!ref.mounted) return true;
    if (response == null) return true; // misafir veya çevrimdışı (kuyrukta)

    final serverLimit = (response['daily_free_limit'] as num?)?.toInt();
    final serverAdState = response['ad_state'] is Map
        ? Map<String, dynamic>.from(response['ad_state'] as Map)
        : null;
    applyServerResponse(
      dailyFreeLimit: serverLimit,
      adStateJson: serverAdState,
    );
    if (response['ok'] == true && serverLimit != null) {
      ref
          .read(studyStatsProvider.notifier)
          .clampDailySolvedForQuotaGrant(
            newDailyFreeLimit: serverLimit,
            grantedAmount: state.config.rewardAmount,
          );
    }
    return response['ok'] == true;
  }

  /// Geçiş reklamı gerçekten gösterildiğinde (impression) sayaçları günceller ve
  /// `record_interstitial` RPC'sini kalıcı kuyrukla sunucuya iletir.
  Future<void> recordInterstitialShown() async {
    final nowUtc = DateTime.now().toUtc();
    final today = turkeyTodayYmd(nowUtc);
    final current = state.adState.normalizedForDay(today);
    final optimistic = current.copyWith(
      interstitialsToday: current.interstitialsToday + 1,
      lastInterstitialAt: nowUtc,
      quizzesSinceLastInterstitial: 0,
    );

    state = state.copyWith(adState: optimistic);
    unawaited(_storage.saveUserAdState(optimistic));

    final response = await _cloudSync.recordInterstitial(
      eventId: generateUuidV4(),
      platform: _platformWireName,
    );
    if (!ref.mounted || response == null) return;
    final serverAdState = response['ad_state'] is Map
        ? Map<String, dynamic>.from(response['ad_state'] as Map)
        : null;
    applyServerResponse(adStateJson: serverAdState);
  }

  /// `warmup` fazındaki tek seferlik balayı bitiş bildiriminin görüldüğünü kaydeder (§6.3).
  void markWarmupNoticeSeen() {
    if (state.warmupNoticeSeen) return;
    state = state.copyWith(warmupNoticeSeen: true);
    unawaited(_storage.saveWarmupNoticeSeen(true));
  }

  /// Oturum kapandığında hesap reklam durumunu temizler; cihaz yüksek su işaretini korur (§8.4).
  void resetForSignOut() {
    state = state.copyWith(
      adState: UserAdState.empty,
      clearLastCompletedQuiz: true,
    );
    unawaited(_storage.saveUserAdState(UserAdState.empty));
  }

  /// Misafir oturumundan hesaba aktarım (`import_guest_progress`) için reklam durumunu döner.
  Map<String, dynamic>? exportGuestAdState() {
    if (state.adState.activeDays <= 0 &&
        state.adState.firstActiveDate == null) {
      return null;
    }
    return state.adState.toJson();
  }

  /// Yalnızca `regular`/`mature` fazında ve `interstitials_enabled` açıkken
  /// geçiş reklamını önceden yükler (§7.4).
  void _maybePreloadInterstitial() {
    if (!state.config.enabled || !state.config.interstitialsEnabled) return;
    final prefs = ref.read(userPreferencesProvider);
    if (prefs.isPro) return;
    final decision = evaluate(
      isPro: prefs.isPro,
      dailySolved: 0,
      dailyFreeLimit: prefs.effectiveDailyFreeLimit(),
    );
    if (decision.phase == AdPhase.regular || decision.phase == AdPhase.mature) {
      AdService.loadInterstitialAd();
    }
  }
}

/// Kademeli reklam politikası provider'ı (`TASK-193`).
final adPolicyProvider = NotifierProvider<AdPolicyNotifier, AdPolicyState>(
  AdPolicyNotifier.new,
);
