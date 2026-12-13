import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sinavist/core/config/supabase_config.dart';
import 'package:sinavist/features/flashcards/data/flashcard_review_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Rozetlerin `StudyStatsState`'te bulunmayan, hesap bazlı sayaçları.
///
/// İkisi de iki platformda AYNI sunucu tablolarından gelir:
/// - [flashcardsReviewed]: `user_flashcard_reviews` kayıt sayısı (en az bir kez
///   çalışılmış kart).
/// - [mistakesResolved]: `user_mistakes` içinde `resolved_at` dolu kayıt sayısı
///   (doğru çözülerek defterden çıkan yanlış).
///
/// Angular/Web Karşılığı: Profil sayfasının `supabase.from(...).select(count)`
/// ile topladığı sayaç nesnesi.
class AchievementExtras {
  final int flashcardsReviewed;
  final int mistakesResolved;

  const AchievementExtras({
    this.flashcardsReviewed = 0,
    this.mistakesResolved = 0,
  });
}

/// Sayaçları yükler. Giriş yapılmışsa sunucu sayısı esas alınır (kart için
/// yerel sayıyla büyük olan seçilir; henüz eşitlenmemiş tekrarları kaybetmemek
/// için). Misafirde kartlar yerel sayılır, yanlış defteri 0'dır.
Future<AchievementExtras> loadAchievementExtras() async {
  final localCards = const FlashcardReviewRepository().allProgress.length;
  final client = SupabaseConfig.clientOrNull;
  final userId = client?.auth.currentUser?.id;
  if (client == null || userId == null) {
    return AchievementExtras(flashcardsReviewed: localCards);
  }
  try {
    final cards = await client
        .from('user_flashcard_reviews')
        .select('card_id')
        .eq('user_id', userId)
        .count(CountOption.exact);
    final resolved = await client
        .from('user_mistakes')
        .select('question_id')
        .eq('user_id', userId)
        .not('resolved_at', 'is', null)
        .count(CountOption.exact);
    return AchievementExtras(
      flashcardsReviewed: cards.count > localCards ? cards.count : localCards,
      mistakesResolved: resolved.count,
    );
  } catch (e) {
    debugPrint('[AchievementExtras] sayaçlar okunamadı: $e');
    return AchievementExtras(flashcardsReviewed: localCards);
  }
}

/// Profil ve İstatistik rozet kartlarının izlediği sayaç sağlayıcısı.
final achievementExtrasProvider = FutureProvider.autoDispose<AchievementExtras>(
  (ref) => loadAchievementExtras(),
);
