import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sinavist/core/config/app_remote_config.dart';
import 'package:sinavist/core/config/supabase_config.dart';

/// Supabase `public.app_config` tablosundan uzaktan konfigürasyonu okuyan servis (TASK-94).
///
/// Angular/Web Karşılığı: `AppConfigService` / Config Loader.
/// Ağ kesintisinde veya çevrimdışıyken [AppRemoteConfig.fallback] dönerek uygulamanın
/// kesintisiz açılmasını garanti eder.
class AppConfigService {
  @visibleForTesting
  static const String selectColumns =
      'min_supported_version, latest_version, is_maintenance_mode, '
      'maintenance_message, store_url, exam_date_overrides, ad_policy';

  static AppRemoteConfig? _cachedConfig;
  static DateTime? _lastFetchTime;
  static Future<AppRemoteConfig>? _inFlightFetch;

  /// Önbellek geçerlilik süresi (1 saat)
  static const Duration cacheTtl = Duration(hours: 1);

  const AppConfigService();

  /// Uzaktan konfigürasyonu çeker. Önbellekte geçerli veri varsa ağ isteği atmaz;
  /// eşzamanlı çağrılarda tek ağ isteğini paylaşır (in-flight dedupe).
  Future<AppRemoteConfig> fetchConfig({bool forceRefresh = false}) {
    if (!forceRefresh && _cachedConfig != null && _lastFetchTime != null) {
      if (DateTime.now().difference(_lastFetchTime!) < cacheTtl) {
        return Future.value(_cachedConfig!);
      }
    }

    if (!forceRefresh && _inFlightFetch != null) {
      return _inFlightFetch!;
    }

    final future = _performFetch();
    _inFlightFetch = future;
    return future;
  }

  Future<AppRemoteConfig> _performFetch() async {
    final client = SupabaseConfig.clientOrNull;
    if (client == null) {
      _inFlightFetch = null;
      return AppRemoteConfig.fallback;
    }

    try {
      final List<dynamic> response = await client
          .from('app_config')
          .select(selectColumns)
          .eq('id', 'global_config')
          .limit(1);

      if (response.isNotEmpty) {
        final row = response.first as Map<String, dynamic>;
        final config = AppRemoteConfig.fromMap(row);
        _cachedConfig = config;
        _lastFetchTime = DateTime.now();
        return config;
      }
    } catch (e) {
      debugPrint(
        '[AppConfigService] fetchConfig hatası (fallback devrede): $e',
      );
    } finally {
      _inFlightFetch = null;
    }

    return AppRemoteConfig.fallback;
  }

  /// Testler için önbelleği temizler.
  static void clearCacheForTest() {
    _cachedConfig = null;
    _lastFetchTime = null;
    _inFlightFetch = null;
  }
}

/// [AppConfigService] Riverpod sağlayıcısı.
final appConfigServiceProvider = Provider<AppConfigService>((ref) {
  return const AppConfigService();
});

/// Aktif [AppRemoteConfig] durumunu sağlayan FutureProvider.
final appRemoteConfigProvider = FutureProvider<AppRemoteConfig>((ref) async {
  final service = ref.watch(appConfigServiceProvider);
  return service.fetchConfig();
});
