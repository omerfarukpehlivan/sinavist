import 'package:flutter/foundation.dart';
import 'package:sinavist/features/profile/data/models/achievement_badge.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Kutlama penceresinin "daha önce gösterildi" kaydı.
///
/// Rozetler [StudyStatsState]'ten hesaplandığı için "yeni kazanılan" bilgisi
/// ayrı saklanır: gösterilmiş rozet kimlikleri hesap (veya misafir) başına
/// tutulur. İlk çalıştırmada kayıt yoksa mevcut açık rozetler sessizce
/// "gösterildi" sayılır; geçmişe dönük pencere yağmaz.
///
/// Angular/Web Karşılığı: `localStorage` içinde tutulan `seenAchievementIds`.
class AchievementCelebrationStore {
  AchievementCelebrationStore._();

  static String _key(String scope) => 'sinavist_achievements_seen_$scope';

  /// Bu oturumda ilk kez kazanılan rozetleri döner ve "gösterildi" olarak
  /// kaydeder. Kayıt yoksa (ilk çalıştırma) hiçbir rozet döndürmez.
  static Future<List<AchievementBadge>> takeNewlyUnlocked({
    required String scope,
    required List<AchievementBadge> badges,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = _key(scope);
      final unlockedIds = badges
          .where((b) => b.isUnlocked)
          .map((b) => b.id)
          .toList();
      final stored = prefs.getStringList(key);
      if (stored == null) {
        // İlk çalıştırma: mevcut rozetleri sessizce işaretle.
        await prefs.setStringList(key, unlockedIds);
        return const [];
      }
      final seen = stored.toSet();
      final fresh = badges
          .where((b) => b.isUnlocked && !seen.contains(b.id))
          .toList();
      if (fresh.isNotEmpty) {
        await prefs.setStringList(key, {...seen, ...unlockedIds}.toList());
      }
      return fresh;
    } catch (e) {
      debugPrint('[AchievementCelebrationStore] okunamadı: $e');
      return const [];
    }
  }
}
