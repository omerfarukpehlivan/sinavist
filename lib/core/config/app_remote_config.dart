import 'dart:convert';

/// Sınavist Uzaktan Yapılandırma ve Sürüm Modeli (TASK-94 & TASK-126).
///
/// Angular/Web Karşılığı: `EnvironmentConfig` / Remote Feature Flags & Schedule Overrides.
class AppRemoteConfig {
  final String minSupportedVersion;
  final String latestVersion;
  final bool isMaintenanceMode;
  final String maintenanceMessage;
  final String storeUrl;

  /// ÖSYM resmî sınav tarihlerini uygulama güncellemesi olmadan ezmek (override)
  /// için kullanılan anahtar -> tarih haritası (`lisans_gk`, `dhbt_2028`, vb.).
  final Map<String, DateTime> examDateOverrides;

  /// `public.app_config.ad_policy` uzaktan reklam politikası JSON nesnesi.
  /// Misafir kullanıcıların da sunucudaki reklam ayarlarını almasını sağlar.
  final Map<String, dynamic>? adPolicy;

  const AppRemoteConfig({
    this.minSupportedVersion = '1.0.0',
    this.latestVersion = '1.0.0',
    this.isMaintenanceMode = false,
    this.maintenanceMessage = 'Sınavist bakımda! KPSS soru havuzumuzu güncelliyoruz. Çok yakında tekrar yayındayız.',
    this.storeUrl =
        'https://play.google.com/store/apps/details?id=com.sinavist.app',
    this.examDateOverrides = const {},
    this.adPolicy,
  });

  /// Çevrimdışı ve hata durumlarında güvenli varsayılan değer.
  static const AppRemoteConfig fallback = AppRemoteConfig();

  factory AppRemoteConfig.fromMap(Map<String, dynamic> map) {
    return AppRemoteConfig(
      minSupportedVersion: (map['min_supported_version'] ?? '1.0.0').toString(),
      latestVersion: (map['latest_version'] ?? '1.0.0').toString(),
      isMaintenanceMode: (map['is_maintenance_mode'] as bool?) ?? false,
      maintenanceMessage:
          (map['maintenance_message'] ??
                  'Sınavist bakımda! KPSS soru havuzumuzu güncelliyoruz. Çok yakında tekrar yayındayız.')
              .toString(),
      storeUrl:
          (map['store_url'] ??
                  'https://play.google.com/store/apps/details?id=com.sinavist.app')
              .toString(),
      examDateOverrides: _parseExamDateOverrides(map['exam_date_overrides']),
      adPolicy: _parseAdPolicy(map['ad_policy']),
    );
  }

  static Map<String, dynamic>? _parseAdPolicy(dynamic raw) {
    if (raw == null) return null;
    if (raw is Map) {
      return Map<String, dynamic>.unmodifiable(Map<String, dynamic>.from(raw));
    }
    if (raw is String && raw.trim().isNotEmpty) {
      try {
        final parsed = jsonDecode(raw);
        if (parsed is Map) {
          return Map<String, dynamic>.unmodifiable(
            Map<String, dynamic>.from(parsed),
          );
        }
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  /// Supabase `jsonb` veya ham JSON string içindeki sınav tarihi geçersiz kılmalarını
  /// (overrides) bozuk/geçersiz değerlerde çökmeden ayrıştırır.
  static Map<String, DateTime> _parseExamDateOverrides(dynamic raw) {
    if (raw == null) return const {};

    Map<dynamic, dynamic>? decodedMap;
    if (raw is Map) {
      decodedMap = raw;
    } else if (raw is String && raw.trim().isNotEmpty) {
      try {
        final parsed = jsonDecode(raw);
        if (parsed is Map) {
          decodedMap = parsed;
        }
      } catch (_) {
        return const {};
      }
    }

    if (decodedMap == null || decodedMap.isEmpty) return const {};

    final result = <String, DateTime>{};
    for (final entry in decodedMap.entries) {
      final key = entry.key.toString().trim();
      if (key.isEmpty || entry.value == null) continue;
      final parsedDate = DateTime.tryParse(entry.value.toString().trim());
      if (parsedDate != null) {
        result[key] = parsedDate;
      }
    }

    return result.isEmpty ? const {} : Map.unmodifiable(result);
  }

  /// Mevcut uygulama sürümünün zorunlu güncelleme gerektirip gerektirmediğini denetler.
  ///
  /// Eğer [currentVersion] < [minSupportedVersion] ise `true` döner (Kullanıcı güncellemeye zorlanır).
  bool isForceUpdateRequired(String currentVersion) {
    return _compareVersions(currentVersion, minSupportedVersion) < 0;
  }

  /// Mevcut uygulama sürümünün yeni bir opsiyonel güncellemesi olup olmadığını denetler.
  bool hasOptionalUpdate(String currentVersion) {
    return _compareVersions(currentVersion, latestVersion) < 0 &&
        !isForceUpdateRequired(currentVersion);
  }

  /// Semantik sürüm karşılaştırıcı (örn. "1.0.2" vs "1.1.0").
  ///
  /// - `v1 < v2` ise `-1`
  /// - `v1 == v2` ise `0`
  /// - `v1 > v2` ise `1` döner.
  static int _compareVersions(String v1, String v2) {
    // "+build" eklerini temizle (örn: "1.0.0+1" -> "1.0.0")
    final clean1 = v1.split('+').first.trim();
    final clean2 = v2.split('+').first.trim();

    final parts1 = clean1.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    final parts2 = clean2.split('.').map((e) => int.tryParse(e) ?? 0).toList();

    final length = parts1.length > parts2.length
        ? parts1.length
        : parts2.length;

    for (var i = 0; i < length; i++) {
      final p1 = i < parts1.length ? parts1[i] : 0;
      final p2 = i < parts2.length ? parts2[i] : 0;

      if (p1 < p2) return -1;
      if (p1 > p2) return 1;
    }

    return 0;
  }
}
