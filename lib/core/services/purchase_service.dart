import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:sinavist/core/config/supabase_config.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Platform bazlı satın alma kanalının çalışma durumunu belirtir (`TASK-145`).
enum PurchaseAvailability { mobileIap, testMock, unavailable }

/// Satın alma başlatma sonucunu taşıyan değişmez (immutable) yanıt modeli.
@immutable
class PurchaseAttemptResult {
  final bool isProGranted;
  final bool launchedExternalCheckout;
  final String? errorMessage;

  const PurchaseAttemptResult({
    required this.isProGranted,
    this.launchedExternalCheckout = false,
    this.errorMessage,
  });
}

/// Sınavist PRO abonelik planları.
enum SubscriptionPlan {
  monthly(
    id: 'sinavist_pro_monthly',
    title: 'Aylık Plan',
    priceText: '55 ₺ / Ay',
    subText: 'Dilediğiniz zaman iptal edebilirsiniz',
    badge: null,
  ),
  sixMonth(
    id: 'sinavist_pro_six_month',
    title: '6 Aylık Plan',
    priceText: '250 ₺ / 6 Ay',
    subText: 'Aylık ~42 ₺ (%24 avantaj)',
    badge: '%24 avantaj',
  ),
  yearly(
    id: 'sinavist_pro_yearly',
    title: 'Yıllık Plan',
    priceText: '400 ₺ / Yıl',
    subText: 'Aylık ~33 ₺ (%39 avantaj)',
    badge: 'Önerilen · %39 avantaj',
  );

  final String id;
  final String title;
  final String priceText;
  final String subText;
  final String? badge;

  const SubscriptionPlan({
    required this.id,
    required this.title,
    required this.priceText,
    required this.subText,
    this.badge,
  });
}

/// RevenueCat (`purchases_flutter`) ve Supabase PRO yetki doğrulama servisi.
///
/// Telefon ve tablette RevenueCat uygulama içi satın alma akışını yönetir,
/// ardından `subscriptions` / `profiles.is_pro` durumunu doğrulayabilir.
class PurchaseService {
  static bool _isConfigured = false;
  static bool _mockMode = false;

  static bool get _isMobilePlatform =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);
  static bool get _isFlutterTest =>
      !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

  /// Test senaryolarında mock satın alma sonucunu etkinleştirir.
  static void enableMockMode() {
    _mockMode = true;
  }

  /// Testler arası servis durumunu sıfırlar.
  @visibleForTesting
  static void resetForTest() {
    _isConfigured = false;
    _mockMode = false;
  }

  /// Aktif cihaz için kullanılabilir ödeme kanalını döner.
  static PurchaseAvailability get availability {
    if (_mockMode) return PurchaseAvailability.testMock;
    if (_isConfigured && _isMobilePlatform) {
      return PurchaseAvailability.mobileIap;
    }
    if (_isFlutterTest) {
      return PurchaseAvailability.testMock;
    }
    return PurchaseAvailability.unavailable;
  }

  /// RevenueCat SDK'sını yalnızca geçerli canlı mağaza anahtarı varken Android/iOS cihazlarda başlatır.
  static Future<void> initializeSafely() async {
    if (_mockMode) return;
    try {
      if (!_isMobilePlatform) {
        _isConfigured = false;
        return;
      }
      // RevenueCat herkese açık SDK anahtarları koda yazılmaz; derlemede
      // `--dart-define=REVENUECAT_ANDROID_KEY=goog_...` /
      // `REVENUECAT_IOS_KEY=appl_...` ile verilir (TASK-164).
      final apiKey = Platform.isAndroid
          ? const String.fromEnvironment('REVENUECAT_ANDROID_KEY')
          : const String.fromEnvironment('REVENUECAT_IOS_KEY');
      // Anahtar yoksa ya da başka platforma aitse native Play/StoreKit
      // SDK'sını kilitlememek için güvenli fallback'te kal (satın alma kapalı).
      final expectedPrefix = Platform.isAndroid ? 'goog_' : 'appl_';
      if (apiKey.isEmpty || !apiKey.startsWith(expectedPrefix)) {
        _isConfigured = false;
        return;
      }
      final configuration = PurchasesConfiguration(apiKey);
      await Purchases.configure(configuration)
          .timeout(const Duration(seconds: 5));
      _isConfigured = true;
    } catch (e) {
      debugPrint('Purchases initialize hatası (güvenli fallback): $e');
      _isConfigured = false;
    }
  }

  /// RevenueCat üzerinden aktif mağaza (App Store / Google Play) fiyatlarını
  /// yerelleştirilmiş metin olarak çeker (Apple 3.1.2 — fiyat tutarlılığı).
  ///
  /// SDK yapılandırılmamışsa veya ağ hatası olursa boş harita döner; arayüz
  /// varsayılan [SubscriptionPlan.priceText] metnine güvenli biçimde düşer.
  static Future<Map<SubscriptionPlan, String>> fetchLocalizedPrices() async {
    if (_mockMode || _isFlutterTest || !_isConfigured) {
      return const <SubscriptionPlan, String>{};
    }
    try {
      final offerings = await Purchases.getOfferings().timeout(
        const Duration(seconds: 5),
      );
      final current = offerings.current;
      if (current == null) return const <SubscriptionPlan, String>{};
      final prices = <SubscriptionPlan, String>{};
      if (current.monthly != null) {
        prices[SubscriptionPlan.monthly] =
            current.monthly!.storeProduct.priceString;
      }
      if (current.sixMonth != null) {
        prices[SubscriptionPlan.sixMonth] =
            current.sixMonth!.storeProduct.priceString;
      }
      if (current.annual != null) {
        prices[SubscriptionPlan.yearly] =
            current.annual!.storeProduct.priceString;
      }
      return prices;
    } catch (e) {
      debugPrint('Purchases fetchLocalizedPrices hatası (fallback): $e');
      return const <SubscriptionPlan, String>{};
    }
  }

  /// Seçilen plan için mağaza içi satın alma akışını başlatır.
  static Future<PurchaseAttemptResult> initiatePurchase(
    SubscriptionPlan plan, {
    String? userId,
    String? email,
  }) async {
    if (_mockMode || _isFlutterTest) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      return const PurchaseAttemptResult(isProGranted: true);
    }

    if (!_isConfigured) {
      return const PurchaseAttemptResult(
        isProGranted: false,
        errorMessage: 'Mağaza ödeme servisi şu an kullanılamıyor.',
      );
    }

    try {
      final offerings = await Purchases.getOfferings();
      final current = offerings.current;
      if (current != null) {
        Package? packageToBuy;
        switch (plan) {
          case SubscriptionPlan.monthly:
            packageToBuy = current.monthly;
            break;
          case SubscriptionPlan.sixMonth:
            packageToBuy = current.sixMonth;
            break;
          case SubscriptionPlan.yearly:
            packageToBuy = current.annual;
            break;
        }

        if (packageToBuy != null) {
          final purchaseResult = await Purchases.purchase(
            PurchaseParams.package(packageToBuy),
          );
          final customerInfo = purchaseResult.customerInfo;
          final active =
              customerInfo.entitlements.active.containsKey('pro') ||
              customerInfo.entitlements.active.containsKey('sinavist_pro');
          return PurchaseAttemptResult(isProGranted: active);
        }
      }
      return const PurchaseAttemptResult(
        isProGranted: false,
        errorMessage: 'Seçilen abonelik paketi mağazada bulunamadı.',
      );
    } catch (e) {
      debugPrint('Purchases purchasePlan hatası: $e');
      return const PurchaseAttemptResult(
        isProGranted: false,
        errorMessage: 'Satın alma işlemi tamamlanamadı veya iptal edildi.',
      );
    }
  }

  /// Seçilen plan için satın alma akışını başlatır (geriye dönük uyumlu bool sarmalayıcı).
  static Future<bool> purchasePlan(SubscriptionPlan plan) async {
    final res = await initiatePurchase(plan);
    return res.isProGranted;
  }

  /// Sunucudaki (`public.subscriptions` ve `public.profiles.is_pro`) gerçek PRO
  /// yetkisini kontrol eder (`TASK-152`).
  static Future<bool> verifyProEntitlement({
    SupabaseClient? clientOverride,
    String? userId,
  }) async {
    final client = clientOverride ?? SupabaseConfig.clientOrNull;
    if (client == null) return false;

    final uid = userId ?? client.auth.currentUser?.id;
    if (uid == null || uid.isEmpty) return false;

    try {
      final sub = await client
          .from('subscriptions')
          .select('status, expires_at')
          .eq('user_id', uid)
          .eq('status', 'active')
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle();

      if (sub != null) {
        final rawExpires = sub['expires_at'] as String?;
        if (rawExpires == null || rawExpires.isEmpty) return true;
        final expiresAt = DateTime.tryParse(rawExpires);
        if (expiresAt != null && expiresAt.isAfter(DateTime.now().toUtc())) {
          return true;
        }
      }

      final profile = await client
          .from('profiles')
          .select('is_pro')
          .eq('id', uid)
          .maybeSingle();
      return profile?['is_pro'] == true;
    } catch (e) {
      debugPrint('verifyProEntitlement hatası: $e');
      return false;
    }
  }

  /// Önceki satın almaları geri yükler (`Restore Purchases` veya sunucu doğrulaması).
  static Future<bool> restorePurchases() async {
    if (_mockMode || _isFlutterTest) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      return true;
    }

    if (!_isConfigured) {
      return verifyProEntitlement();
    }

    try {
      final customerInfo = await Purchases.restorePurchases();
      return customerInfo.entitlements.active.containsKey('pro') ||
          customerInfo.entitlements.active.containsKey('sinavist_pro');
    } catch (e) {
      debugPrint('Purchases restorePurchases hatası: $e');
      return false;
    }
  }
}
