import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Açılış paketi (`get_sync_bundle`) ve misafir aktarımı için cihazda tutulan
/// küçük senkron işaretleri (`TASK-189`).
///
/// - `since`: hesabın son başarılı paketindeki sunucu saati. Uygulama yeniden
///   açıldığında yalnızca o andan beri değişenler istenir.
/// - Bekleyen misafir aktarımı: gönderilemeyen paket (import_id ile) saklanır ve
///   bir sonraki açılışta aynı id ile yeniden gönderilir (sunucu idempotent).
/// - Aktarım tamamlandı işareti: aynı oturumda ikinci kez aktarım yapılmasını
///   (birleşmiş veriyi tekrar göndermeyi) önler; çıkışta silinir.
///
/// Angular/Web karşılığı: `localStorage` üzerinde küçük bir `SyncStateService`.
class SyncBundleStore {
  const SyncBundleStore();

  static const String _sincePrefix = 'sinavist_sync_bundle_since_v1_';
  static const String _pendingImportKey = 'sinavist_guest_import_pending_v1';
  static const String _importDoneKey = 'sinavist_guest_import_done_v1';

  Future<DateTime?> loadSince(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('$_sincePrefix$userId');
    return raw == null ? null : DateTime.tryParse(raw);
  }

  Future<void> saveSince(String userId, DateTime serverTime) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      '$_sincePrefix$userId',
      serverTime.toUtc().toIso8601String(),
    );
  }

  /// Bekleyen aktarım paketi (`{user_id, payload}`), yoksa `null`.
  Future<Map<String, dynamic>?> loadPendingImport(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_pendingImportKey);
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map && decoded['user_id'] == userId) {
        final payload = decoded['payload'];
        if (payload is Map) return Map<String, dynamic>.from(payload);
      }
    } catch (_) {}
    return null;
  }

  Future<void> savePendingImport(
    String userId,
    Map<String, dynamic> payload,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _pendingImportKey,
      jsonEncode({'user_id': userId, 'payload': payload}),
    );
  }

  Future<void> clearPendingImport() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_pendingImportKey);
  }

  Future<bool> isImportDone(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_importDoneKey) == userId;
  }

  Future<void> markImportDone(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_importDoneKey, userId);
  }

  /// Çıkışta: hesap işaretlerini siler (bekleyen aktarım paketi korunur ki
  /// çevrimdışı çıkış yapılsa bile veri kaybolmasın; yalnız aynı hesapla gönderilir).
  Future<void> clearForSignOut(String? userId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_importDoneKey);
    if (userId != null) await prefs.remove('$_sincePrefix$userId');
  }
}
