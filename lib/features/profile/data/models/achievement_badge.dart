import 'package:flutter/material.dart';
import 'package:sinavist/features/profile/data/achievement_extras.dart';
import 'package:sinavist/features/stats/data/league_tiers.dart';
import 'package:sinavist/features/stats/data/study_stats_notifier.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

/// Kademeli rozetlerin seviyesi. Kademesiz rozetlerde `null` kullanılır.
enum AchievementTier {
  bronze('Bronz'),
  silver('Gümüş'),
  gold('Altın'),
  platinum('Platin');

  final String label;
  const AchievementTier(this.label);
}

/// Rozet kurallarının girdisi. Web'deki `calculateAchievementBadges` ile
/// AYNI alanlar; kurallar `docs/parity_fixtures/achievements.json` ile iki
/// platformda birlikte test edilir.
class AchievementInput {
  final int totalSolved;
  final int totalCorrect;
  final int streakDays;
  final Map<String, int> lessonSolved;
  final int totalXp;
  final bool hasNightStudy;
  final bool hasEarlyStudy;
  final bool hasAnySession;

  /// Tamamlanan deneme sınavı (oturum türü `mock_exam`) sayısı.
  final int mockExamCount;

  /// Sunucuda kaydı olan (en az bir kez çalışılmış) bilgi kartı sayısı.
  final int flashcardsReviewed;

  /// Doğru çözülerek yanlış defterinden çıkan (`resolved_at` dolu) soru sayısı.
  final int mistakesResolved;

  const AchievementInput({
    this.totalSolved = 0,
    this.totalCorrect = 0,
    this.streakDays = 0,
    this.lessonSolved = const {},
    this.totalXp = 0,
    this.hasNightStudy = false,
    this.hasEarlyStudy = false,
    this.hasAnySession = false,
    this.mockExamCount = 0,
    this.flashcardsReviewed = 0,
    this.mistakesResolved = 0,
  });

  /// Çalışma istatistiklerinden rozet girdisini üretir.
  factory AchievementInput.fromStats(
    StudyStatsState stats, {
    AchievementExtras extras = const AchievementExtras(),
  }) {
    bool inRange(int from, int to) => stats.sessionHistory.any((s) {
      final h = s.completedAt.hour;
      return h >= from && h < to;
    });
    return AchievementInput(
      totalSolved: stats.totalSolved,
      totalCorrect: stats.totalCorrect,
      streakDays: stats.streakDays,
      lessonSolved: stats.solvedByLesson,
      totalXp: stats.totalXp,
      // 22:00-04:59 gece, 05:00-08:59 sabah.
      hasNightStudy: stats.sessionHistory.any((s) {
        final h = s.completedAt.hour;
        return h >= 22 || h < 5;
      }),
      hasEarlyStudy: inRange(5, 9),
      hasAnySession: stats.sessionHistory.isNotEmpty,
      mockExamCount: stats.sessionHistory
          .where((s) => s.sessionMode == 'mock_exam')
          .length,
      flashcardsReviewed: extras.flashcardsReviewed,
      mistakesResolved: extras.mistakesResolved,
    );
  }

  int get accuracyPercent =>
      totalSolved == 0 ? 0 : ((totalCorrect * 100) / totalSolved).round();
}

/// Memur adayının motivasyonunu ve çalışma istikrarını artıran
/// Duolingo/UWorld stili KPSS Başarı Madalyası modeli.
///
/// Web/Angular Karşılığı: Gamification Badge / Achievement DTO.
class AchievementBadge {
  final String id;
  final String title;
  final String description;
  final IconData icon;
  final bool isUnlocked;
  final String progressText;
  final AchievementTier? tier;

  const AchievementBadge({
    required this.id,
    required this.title,
    required this.description,
    required this.icon,
    required this.isUnlocked,
    required this.progressText,
    this.tier,
  });

  /// Kademe etiketiyle birlikte görünen ad (ör. `Soru Avcısı · Bronz`).
  String get displayTitle => tier == null ? title : '$title · ${tier!.label}';

  /// Kullanıcının mevcut [StudyStatsState] verilerine göre tüm rozetlerin
  /// kilit ve ilerleme durumlarını hesaplar.
  static List<AchievementBadge> calculateBadges(
    StudyStatsState stats, {
    AchievementExtras extras = const AchievementExtras(),
  }) => evaluate(AchievementInput.fromStats(stats, extras: extras));

  /// Saf kural fonksiyonu: ortak sözleşmeye (`achievements.json`) birebir uyar.
  static List<AchievementBadge> evaluate(AchievementInput i) {
    final acc = i.accuracyPercent;
    int lesson(String name) => i.lessonSolved[name] ?? 0;

    String progress(bool done, String text) => done ? 'Kazanıldı' : text;

    AchievementBadge volume(String id, int n, AchievementTier tier) {
      final done = i.totalSolved >= n;
      return AchievementBadge(
        id: id,
        title: 'Soru Avcısı',
        tier: tier,
        description: 'Toplam $n soru çözün.',
        icon: PhosphorIconsFill.target,
        isUnlocked: done,
        progressText: progress(done, '${i.totalSolved}/$n Soru'),
      );
    }

    AchievementBadge streak(
      String id,
      int n,
      AchievementTier tier, {
      String? description,
    }) {
      final done = i.streakDays >= n;
      return AchievementBadge(
        id: id,
        title: '$n Günlük Seri',
        tier: tier,
        description: description ?? 'Aralıksız $n gün soru çözün.',
        icon: PhosphorIconsFill.fire,
        isUnlocked: done,
        progressText: progress(done, '${i.streakDays}/$n Gün'),
      );
    }

    AchievementBadge expert(
      String id,
      String lessonName,
      String title,
      IconData icon,
    ) {
      final solved = lesson(lessonName);
      final done = solved >= 50;
      return AchievementBadge(
        id: id,
        title: title,
        description: '$lessonName dersinden 50 soru çözün.',
        icon: icon,
        isUnlocked: done,
        progressText: progress(done, '$solved/50 Soru'),
      );
    }

    AchievementBadge mock(String id, int n, AchievementTier tier) {
      final done = i.mockExamCount >= n;
      return AchievementBadge(
        id: id,
        title: 'Deneme Sınavı',
        tier: tier,
        description: n == 1
            ? 'İlk deneme sınavınızı tamamlayın.'
            : '$n deneme sınavı tamamlayın.',
        icon: PhosphorIconsFill.exam,
        isUnlocked: done,
        progressText: progress(done, '${i.mockExamCount}/$n Deneme'),
      );
    }

    final hasFirst = i.totalSolved >= 1 || i.hasAnySession;
    final hasAcc80 = i.totalSolved >= 10 && acc >= 80;
    final hasAcc90 = i.totalSolved >= 50 && acc >= 90;
    final hasSilver = LeagueTiers.hasReached(i.totalXp, LeagueTiers.silver);
    final hasGold = LeagueTiers.hasReached(i.totalXp, LeagueTiers.gold);
    final hasTrap = i.totalCorrect >= 5;

    return [
      AchievementBadge(
        id: 'first_claw',
        title: 'İlk Adım',
        description: 'İlk KPSS konu testinizi başarıyla tamamlayın.',
        icon: PhosphorIconsFill.footprints,
        isUnlocked: hasFirst,
        progressText: progress(hasFirst, '${i.totalSolved}/1 Soru'),
      ),
      volume('volume_100', 100, AchievementTier.bronze),
      volume('volume_500', 500, AchievementTier.silver),
      volume('volume_1000', 1000, AchievementTier.gold),
      volume('volume_5000', 5000, AchievementTier.platinum),
      streak('streak_3', 3, AchievementTier.bronze),
      streak(
        'streak_monster',
        7,
        AchievementTier.silver,
        description: 'Aralıksız 7 gün soru çözerek haftalık seriyi tamamlayın.',
      ),
      streak('streak_14', 14, AchievementTier.gold),
      streak('streak_30', 30, AchievementTier.platinum),
      AchievementBadge(
        id: 'accuracy_jump',
        title: 'Yüksek İsabet',
        tier: AchievementTier.bronze,
        description: 'En az 10 soru çözüp %80 ve üzeri başarı yakalayın.',
        icon: PhosphorIconsFill.lightning,
        isUnlocked: hasAcc80,
        progressText: progress(hasAcc80, '%$acc Başarı'),
      ),
      AchievementBadge(
        id: 'accuracy_90',
        title: 'Keskin Nişancı',
        tier: AchievementTier.gold,
        description: 'En az 50 soru çözüp %90 ve üzeri başarı yakalayın.',
        icon: PhosphorIconsFill.crosshair,
        isUnlocked: hasAcc90,
        progressText: progress(hasAcc90, '%$acc · ${i.totalSolved}/50 Soru'),
      ),
      mock('mock_1', 1, AchievementTier.bronze),
      mock('mock_5', 5, AchievementTier.silver),
      mock('mock_10', 10, AchievementTier.gold),
      AchievementBadge(
        id: 'card_100',
        title: 'Bilgi Kartı Ustası',
        description: '100 farklı bilgi kartını çalışın.',
        icon: PhosphorIconsFill.cards,
        isUnlocked: i.flashcardsReviewed >= 100,
        progressText: progress(
          i.flashcardsReviewed >= 100,
          '${i.flashcardsReviewed}/100 Kart',
        ),
      ),
      AchievementBadge(
        id: 'mistake_20',
        title: 'Yanlış Defteri Temizleyici',
        description: 'Yanlış defterinden 20 soruyu doğru çözerek temizleyin.',
        icon: PhosphorIconsFill.notebook,
        isUnlocked: i.mistakesResolved >= 20,
        progressText: progress(
          i.mistakesResolved >= 20,
          '${i.mistakesResolved}/20 Soru',
        ),
      ),
      expert(
        'history_conqueror',
        'Tarih',
        'Tarih Uzmanı',
        PhosphorIconsFill.scroll,
      ),
      expert(
        'geography_expert',
        'Coğrafya',
        'Coğrafya Uzmanı',
        PhosphorIconsFill.mapTrifold,
      ),
      expert(
        'civics_expert',
        'Vatandaşlık',
        'Vatandaşlık Uzmanı',
        PhosphorIconsFill.scales,
      ),
      expert(
        'turkish_expert',
        'Türkçe',
        'Türkçe Uzmanı',
        PhosphorIconsFill.bookOpenText,
      ),
      expert(
        'math_expert',
        'Matematik & Geometri',
        'Matematik Uzmanı',
        PhosphorIconsFill.calculator,
      ),
      expert(
        'current_expert',
        'Güncel Bilgiler',
        'Güncel Bilgiler Uzmanı',
        PhosphorIconsFill.newspaper,
      ),
      AchievementBadge(
        id: 'league_silver',
        title: LeagueTiers.silver.name,
        description:
            '${LeagueTiers.silver.minXp} XP toplayarak ligde yükselin.',
        icon: PhosphorIconsFill.shieldCheck,
        isUnlocked: hasSilver,
        progressText: progress(
          hasSilver,
          '${i.totalXp}/${LeagueTiers.silver.minXp} XP',
        ),
      ),
      AchievementBadge(
        id: 'league_gold',
        title: LeagueTiers.gold.name,
        description: '${LeagueTiers.gold.minXp} XP toplayarak ligde yükselin.',
        icon: PhosphorIconsFill.crown,
        isUnlocked: hasGold,
        progressText: progress(
          hasGold,
          '${i.totalXp}/${LeagueTiers.gold.minXp} XP',
        ),
      ),
      AchievementBadge(
        id: 'night_owl',
        title: 'Gece Çalışması',
        description: 'Saat 22:00\'den sonra sessiz saatlerde soru çözün.',
        icon: PhosphorIconsFill.moon,
        isUnlocked: i.hasNightStudy,
        progressText: progress(i.hasNightStudy, '22:00 Sonrası'),
      ),
      AchievementBadge(
        id: 'early_bird',
        title: 'Erken Kalkan',
        description: 'Sabah 05:00 ile 09:00 arasında bir test tamamlayın.',
        icon: PhosphorIconsFill.sun,
        isUnlocked: i.hasEarlyStudy,
        progressText: progress(i.hasEarlyStudy, '05:00-09:00'),
      ),
      AchievementBadge(
        id: 'trap_defuser',
        title: 'Çeldirici Avcısı',
        description: 'ÖSYM çeldirici tuzaklarını aşarak en az 5 doğru yapın.',
        icon: PhosphorIconsFill.shieldWarning,
        isUnlocked: hasTrap,
        progressText: progress(hasTrap, '${i.totalCorrect}/5 Doğru'),
      ),
    ];
  }
}

/// [AchievementBadge.calculateBadges] için üst düzey yardımcı fonksiyon.
List<AchievementBadge> calculateBadges(StudyStatsState stats) =>
    AchievementBadge.calculateBadges(stats);
