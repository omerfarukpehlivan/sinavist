import 'package:flutter/foundation.dart';
import 'package:sinavist/core/services/local_storage_service.dart';
import 'package:sinavist/features/quiz/data/models/scratchpad_prefs.dart';

/// Karalama kâğıdı tercihlerini cihaz yerel depolamasından okuyan ve kaydeden depo.
///
/// Web/Angular Karşılığı: `localStorage` tabanlı `useScratchpadPrefs` kancası.
class ScratchpadPrefsRepository {
  ScratchpadPrefsRepository({LocalStorageService? storage})
    : _storage = storage ?? LocalStorageService();

  final LocalStorageService _storage;

  /// Kayıtlı tercihleri okur; erişim hatasında veya bozuk kayıtta varsayılanı döner.
  Future<ScratchpadPrefs> load() async {
    try {
      return ScratchpadPrefs.parse(await _storage.loadScratchpadPrefsJson());
    } catch (e) {
      debugPrint('ScratchpadPrefsRepository.load hatası: $e');
      return ScratchpadPrefs.defaults;
    }
  }

  /// Tercihleri cihaz yerel depolamasına yazar; hata olursa sessizce günlüğe yazar.
  Future<void> save(ScratchpadPrefs prefs) async {
    try {
      await _storage.saveScratchpadPrefsJson(prefs.toJsonString());
    } catch (e) {
      debugPrint('ScratchpadPrefsRepository.save hatası: $e');
    }
  }
}
