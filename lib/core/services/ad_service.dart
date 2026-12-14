import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

/// Google AdMob Ödüllü Video Reklam (Rewarded Ad) Servisi.
///
/// Günlük 30 soru limiti bittiğinde kullanıcıya +20 soru hakkı kazandırır.
///
/// Reklam yüklenmeden önce Google UMP (User Messaging Platform) ile kullanıcı
/// rızası toplanır (AB/GDPR ve KVKK). Rıza yoksa SDK başlatılmaz ve reklam
/// istenmez (TASK-164).
///
/// Reklam birimi kimlikleri koda yazılmaz; derleme sırasında
/// `--dart-define` (ya da `--dart-define-from-file`) ile verilir. Web'deki
/// `.env` / `environment.prod.ts` dosyalarının Flutter'daki karşılığıdır.
class AdService {
  static bool _isInitialized = false;
  static bool _mockMode = false;
  static RewardedAd? _rewardedAd;
  static InterstitialAd? _interstitialAd;
  static bool _isLoading = false;
  static bool _isLoadingInterstitial = false;
  static bool _pendingInterstitialPreload = false;
  static bool _canRequestAds = false;
  static bool? _testCanRequestAdsOverride;
  static bool _forceRewardedUnavailableForTest = false;
  static bool _forceInterstitialReadyForTest = false;
  static ConsentStatus _consentStatus = ConsentStatus.unknown;

  /// Profilde "Reklam tercihlerini değiştir" girişinin gösterilip
  /// gösterilmeyeceği. UMP, kullanıcının bölgesine göre belirler.
  ///
  /// `ValueNotifier`, Angular'daki bir `signal()` gibi dinlenebilir tek değerdir.
  static final ValueNotifier<bool> privacyOptionsRequired = ValueNotifier(
    false,
  );

  static const String _androidRewardedId = String.fromEnvironment(
    'ADMOB_ANDROID_REWARDED_ID',
  );
  static const String _iosRewardedId = String.fromEnvironment(
    'ADMOB_IOS_REWARDED_ID',
  );
  static const String _androidInterstitialId = String.fromEnvironment(
    'ADMOB_ANDROID_INTERSTITIAL_ID',
  );
  static const String _iosInterstitialId = String.fromEnvironment(
    'ADMOB_IOS_INTERSTITIAL_ID',
  );

  /// Google'ın herkese açık test reklam birimleri (yalnızca debug/profile).
  static const String _androidTestRewardedId =
      'ca-app-pub-3940256099942544/5224354917';
  static const String _iosTestRewardedId =
      'ca-app-pub-3940256099942544/1712485313';
  static const String _androidTestInterstitialId =
      'ca-app-pub-3940256099942544/1033173712';
  static const String _iosTestInterstitialId =
      'ca-app-pub-3940256099942544/4411468910';

  static bool get _isMobilePlatform =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);
  static bool get _isFlutterTest =>
      !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

  /// Test senaryolarında mock modu etkinleştirir.
  static void enableMockMode() {
    _mockMode = true;
  }

  /// Testlerde UMP `canRequestAds` durumunu geçersiz kılar (`docs/ad_policy.md` §6.4).
  @visibleForTesting
  static void setCanRequestAdsForTest(bool? value) {
    _testCanRequestAdsOverride = value;
  }

  /// Testlerde ödüllü reklamın yüklü olmama durumunu simüle eder (§6.4).
  @visibleForTesting
  static void setRewardedUnavailableForTest(bool unavailable) {
    _forceRewardedUnavailableForTest = unavailable;
  }

  /// Testlerde geçiş reklamının yüklü olduğunu simüle eder (§7.3).
  @visibleForTesting
  static void setInterstitialReadyForTest(bool ready) {
    _forceInterstitialReadyForTest = ready;
  }

  /// Testler arası reklam servis durumunu sıfırlar.
  @visibleForTesting
  static void resetForTest() {
    _isInitialized = false;
    _mockMode = false;
    _rewardedAd = null;
    _interstitialAd = null;
    _isLoading = false;
    _isLoadingInterstitial = false;
    _pendingInterstitialPreload = false;
    _canRequestAds = false;
    _testCanRequestAdsOverride = null;
    _forceRewardedUnavailableForTest = false;
    _forceInterstitialReadyForTest = false;
    _consentStatus = ConsentStatus.unknown;
    privacyOptionsRequired.value = false;
  }

  /// UMP rızasına göre reklam istenip istenemeyeceği (§6.4, §8.7).
  static bool get canRequestAds {
    if (_testCanRequestAdsOverride != null) return _testCanRequestAdsOverride!;
    if (_mockMode || _isFlutterTest) return true;
    return _canRequestAds;
  }

  /// Ödüllü reklamların mevcut ortamda desteklenip desteklenmediğini döner.
  static bool get isRewardedAdSupported {
    if (_mockMode) return true;
    if (_isFlutterTest) return true;
    return _isMobilePlatform && rewardedAdUnitId.isNotEmpty;
  }

  /// Ödüllü reklamın şu an gösterime hazır (yüklü) olup olmadığını döner (§6.4).
  static bool get isRewardedAdReady {
    if (!canRequestAds || !isRewardedAdSupported) return false;
    if (_forceRewardedUnavailableForTest) return false;
    if (_mockMode || _isFlutterTest) return true;
    return _isInitialized && _rewardedAd != null;
  }

  /// Geçiş reklamının şu an gösterime hazır (yüklü) olup olmadığını döner (§7.3).
  static bool get isInterstitialAdReady {
    if (!canRequestAds) return false;
    if (_forceInterstitialReadyForTest) return true;
    if (_mockMode) return true;
    return _isInitialized && _interstitialAd != null;
  }

  /// Platforma göre ödüllü reklam birimi kimliği.
  ///
  /// Release derlemede `--dart-define` ile kimlik verilmediyse boş döner ve
  /// reklam kapalı kalır; test kimliği hiçbir zaman mağaza sürümüne girmez.
  static String get rewardedAdUnitId {
    if (kIsWeb) return '';
    if (Platform.isAndroid) {
      return _resolveUnitId(_androidRewardedId, _androidTestRewardedId);
    }
    if (Platform.isIOS) {
      return _resolveUnitId(_iosRewardedId, _iosTestRewardedId);
    }
    return '';
  }

  /// Platforma göre geçiş reklamı (interstitial) birimi kimliği (`TASK-193`).
  ///
  /// Release derlemede `--dart-define` ile kimlik verilmediyse boş döner ve
  /// geçiş reklamı kapalı kalır; test kimliği mağaza sürümüne girmez.
  static String get interstitialAdUnitId {
    if (kIsWeb) return '';
    if (Platform.isAndroid) {
      return _resolveUnitId(_androidInterstitialId, _androidTestInterstitialId);
    }
    if (Platform.isIOS) {
      return _resolveUnitId(_iosInterstitialId, _iosTestInterstitialId);
    }
    return '';
  }

  static String _resolveUnitId(String configured, String testId) {
    if (configured.isNotEmpty) return configured;
    return kReleaseMode ? '' : testId;
  }

  /// Rızayı toplar, izin varsa Mobile Ads SDK'yı zaman aşımı korumasıyla başlatır.
  static Future<void> initializeSafely() async {
    if (_mockMode) return;
    try {
      if (!_isMobilePlatform || _isFlutterTest) {
        _isInitialized = false;
        return;
      }
      if (rewardedAdUnitId.isEmpty) {
        debugPrint('AdMob: reklam birimi kimliği verilmedi, reklamlar kapalı.');
        return;
      }

      await _gatherConsent();
      await _refreshConsentState();
      await _initializeSdkIfAllowed();
    } catch (e) {
      debugPrint('AdMob initialize hatası (reklamlar kapalı): $e');
      _isInitialized = false;
    }
  }

  /// UMP rıza bilgisini günceller ve gerekiyorsa rıza formunu gösterir.
  ///
  /// Ağ hatasında önceki oturumdan kalan rıza durumuyla devam edilir.
  static Future<void> _gatherConsent() async {
    final updated = Completer<void>();
    ConsentInformation.instance.requestConsentInfoUpdate(
      ConsentRequestParameters(),
      () => updated.complete(),
      (FormError error) {
        debugPrint('UMP rıza bilgisi güncellenemedi: ${error.message}');
        updated.complete();
      },
    );
    await updated.future.timeout(const Duration(seconds: 8));

    final dismissed = Completer<void>();
    await ConsentForm.loadAndShowConsentFormIfRequired((FormError? error) {
      if (error != null) {
        debugPrint('UMP rıza formu hatası: ${error.message}');
      }
      dismissed.complete();
    });
    await dismissed.future;
  }

  static Future<void> _refreshConsentState() async {
    _canRequestAds = await ConsentInformation.instance.canRequestAds();
    _consentStatus = await ConsentInformation.instance.getConsentStatus();
    final status = await ConsentInformation.instance
        .getPrivacyOptionsRequirementStatus();
    privacyOptionsRequired.value =
        status == PrivacyOptionsRequirementStatus.required;
  }

  static Future<void> _initializeSdkIfAllowed() async {
    if (!_canRequestAds) {
      debugPrint('AdMob: kullanıcı rızası yok, reklam istenmeyecek.');
      return;
    }
    if (_isInitialized) {
      loadRewardedAd();
      if (_pendingInterstitialPreload) {
        _pendingInterstitialPreload = false;
        loadInterstitialAd();
      }
      return;
    }
    try {
      await MobileAds.instance.initialize().timeout(const Duration(seconds: 5));
    } on TimeoutException {
      // Yavaş cihaz/ağda (soğuk WebView + adaptör başlatma) 5 sn aşılabilir.
      // SDK arka planda başlatmayı sürdürür ve reklam istekleri sıraya alınır;
      // zaman aşımını hata sayıp oturum boyunca reklamları kapatmıyoruz.
      debugPrint('AdMob initialize 5 sn içinde bitmedi; arka planda sürüyor.');
    }
    _isInitialized = true;
    loadRewardedAd();
    if (_pendingInterstitialPreload) {
      _pendingInterstitialPreload = false;
      loadInterstitialAd();
    }
  }

  /// Profil > Hukuki & Gizlilik altındaki "Reklam tercihlerini değiştir"
  /// girişinden çağrılır; UMP gizlilik seçenekleri formunu açar.
  static Future<void> showPrivacyOptionsForm() async {
    if (_mockMode || !_isMobilePlatform || _isFlutterTest) return;
    try {
      final dismissed = Completer<void>();
      await ConsentForm.showPrivacyOptionsForm((FormError? error) {
        if (error != null) {
          debugPrint('UMP gizlilik seçenekleri hatası: ${error.message}');
        }
        dismissed.complete();
      });
      await dismissed.future;
      await _refreshConsentState();
      if (!_canRequestAds) {
        _rewardedAd?.dispose();
        _rewardedAd = null;
        _interstitialAd?.dispose();
        _interstitialAd = null;
        _pendingInterstitialPreload = false;
        return;
      }
      await _initializeSdkIfAllowed();
    } catch (e) {
      debugPrint('Reklam tercihleri açılamadı: $e');
    }
  }

  /// Reklam isteği: kişiselleştirme yalnızca açık rızayla.
  ///
  /// - iOS: App Tracking Transparency (ATT) izni istenmediği için her zaman
  ///   kişiselleştirilmemiş reklam (`PrivacyInfo.xcprivacy` içindeki
  ///   `NSPrivacyTracking = false` ile tutarlı, Apple 5.1.2).
  /// - Android: Yalnızca kullanıcı UMP rıza formunda rıza verdiyse
  ///   ([ConsentStatus.obtained]) normal istek gönderilir; SDK verilen
  ///   tercihleri (TCF) kendisi uygular. Rıza formu gösterilmeyen bölgelerde
  ///   (ör. Türkiye, `notRequired`) kişiselleştirilmemiş reklam istenir.
  ///   Gizlilik metnindeki "kişiselleştirilmiş reklam yalnızca açık
  ///   rızanızla" taahhüdü (KVKK m.5/1) bununla karşılanır.
  @visibleForTesting
  static AdRequest buildAdRequest({
    required bool isIos,
    required ConsentStatus consentStatus,
  }) {
    final personalizedAllowed =
        !isIos && consentStatus == ConsentStatus.obtained;
    return personalizedAllowed
        ? const AdRequest()
        : const AdRequest(nonPersonalizedAds: true);
  }

  /// Bir sonraki ödüllü video reklamı önceden belleğe yükler.
  static void loadRewardedAd() {
    if (_mockMode ||
        !_isInitialized ||
        !_canRequestAds ||
        _isLoading ||
        !_isMobilePlatform) {
      return;
    }
    _isLoading = true;

    RewardedAd.load(
      adUnitId: rewardedAdUnitId,
      request: buildAdRequest(
        isIos: Platform.isIOS,
        consentStatus: _consentStatus,
      ),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) {
          _rewardedAd = ad;
          _isLoading = false;
        },
        onAdFailedToLoad: (error) {
          debugPrint('Ödüllü reklam yüklenemedi: $error');
          _rewardedAd = null;
          _isLoading = false;
        },
      ),
    );
  }

  /// Ödüllü reklamı gösterir ve reklam kapatılana kadar bekler.
  ///
  /// Reklam izlenip ödül kazanıldığında [onUserEarnedReward] geri çağrılır ve
  /// `true` döner; kullanıcı reklamı bitirmeden kapatırsa veya reklam yüklü
  /// değilse `false` döner.
  static Future<bool> showRewardedAd({
    required VoidCallback onUserEarnedReward,
    VoidCallback? onAdDismissed,
  }) async {
    if (_mockMode ||
        (!_isInitialized && _isFlutterTest) ||
        (_isInitialized && _rewardedAd == null && _isFlutterTest)) {
      // Test simülasyonu: 100ms sonra ödülü ver
      await Future<void>.delayed(const Duration(milliseconds: 100));
      onUserEarnedReward();
      onAdDismissed?.call();
      return true;
    }

    if (!_isInitialized || _rewardedAd == null) {
      onAdDismissed?.call();
      return false;
    }

    final ad = _rewardedAd!;
    _rewardedAd = null;
    final completer = Completer<bool>();
    var earned = false;

    void grantOnce() {
      if (earned) return;
      earned = true;
      onUserEarnedReward();
    }

    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (dismissedAd) {
        dismissedAd.dispose();
        loadRewardedAd();
        onAdDismissed?.call();
        if (!completer.isCompleted) completer.complete(earned);
      },
      onAdFailedToShowFullScreenContent: (failedAd, error) {
        debugPrint('Reklam gösterilemedi: $error');
        failedAd.dispose();
        loadRewardedAd();
        // Hata durumunda kullanıcıyı mağdur etmemek için ödülü ver
        grantOnce();
        onAdDismissed?.call();
        if (!completer.isCompleted) completer.complete(true);
      },
    );

    try {
      await ad.show(
        onUserEarnedReward: (AdWithoutView ad, RewardItem reward) {
          grantOnce();
        },
      );
    } catch (e) {
      debugPrint('Ödüllü reklam show hatası: $e');
      ad.dispose();
      loadRewardedAd();
      grantOnce();
      onAdDismissed?.call();
      if (!completer.isCompleted) completer.complete(true);
    }

    return completer.future;
  }

  /// Geçiş reklamını (interstitial) önceden belleğe yükler (`TASK-193`, §7.4).
  ///
  /// Yalnızca `regular`/`mature` fazında ve `interstitials_enabled` açıkken
  /// çağrılır; UMP rızası ve iOS kişiselleştirilmemiş reklam kuralı aynen geçerlidir.
  static void loadInterstitialAd() {
    if (_mockMode || !_isMobilePlatform || interstitialAdUnitId.isEmpty) {
      return;
    }
    if (!_isInitialized) {
      // SDK açılışta henüz hazır değilse isteği kuyruğa al; _initializeSdkIfAllowed
      // tamamlandığında otomatik olarak ön yükleme başlatılır.
      _pendingInterstitialPreload = true;
      return;
    }
    if (!_canRequestAds ||
        _isLoadingInterstitial ||
        _interstitialAd != null) {
      return;
    }
    _pendingInterstitialPreload = false;
    _isLoadingInterstitial = true;

    InterstitialAd.load(
      adUnitId: interstitialAdUnitId,
      request: buildAdRequest(
        isIos: Platform.isIOS,
        consentStatus: _consentStatus,
      ),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          _interstitialAd = ad;
          _isLoadingInterstitial = false;
        },
        onAdFailedToLoad: (error) {
          debugPrint('Geçiş reklamı yüklenemedi: $error');
          _interstitialAd = null;
          _isLoadingInterstitial = false;
        },
      ),
    );
  }

  /// Yüklü geçiş reklamını gösterir; reklam gerçekten gösterilip kapandıysa `true` döner.
  ///
  /// Yüklü değilse veya gösterilemezse `false` döner (ilke 4: sayaçlar değişmez).
  static Future<bool> showInterstitialAd() async {
    if (!canRequestAds) return false;
    if (_forceInterstitialReadyForTest || _mockMode) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      return true;
    }
    if (!_isInitialized || _interstitialAd == null) {
      return false;
    }

    final ad = _interstitialAd!;
    _interstitialAd = null;
    final completer = Completer<bool>();
    var didShow = false;

    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdShowedFullScreenContent: (_) {
        didShow = true;
      },
      onAdDismissedFullScreenContent: (dismissedAd) {
        dismissedAd.dispose();
        if (!completer.isCompleted) completer.complete(didShow);
      },
      onAdFailedToShowFullScreenContent: (failedAd, error) {
        debugPrint('Geçiş reklamı gösterilemedi: $error');
        failedAd.dispose();
        if (!completer.isCompleted) completer.complete(false);
      },
    );

    try {
      await ad.show();
    } catch (e) {
      debugPrint('Geçiş reklamı show hatası: $e');
      ad.dispose();
      if (!completer.isCompleted) completer.complete(false);
    }
    return completer.future;
  }
}
