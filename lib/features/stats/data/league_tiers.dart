/// Haftalık lig kademesi (`profiles.league_tier`) için tek kaynak kural.
///
/// Eşikler TASK-24'te tanımlandı, TASK-184 ile web (`sinavist-web`
/// `src/domain/league.ts`) aynı kurala bağlandı. İki platformun aynı XP için
/// aynı kademe adını vermesi `docs/parity_fixtures/league_tier.json` ile
/// test edilir; eşik değişirse önce o fixture güncellenmelidir.
///
/// Angular/Web Karşılığı: Bileşenlerde tekrar tekrar yazılan `if/else`
/// eşiklerini tek bir saf `LeagueService` fonksiyonuna toplamak gibi.
library;

/// Tek bir lig kademesi: görünen ad ve kademeye girmek için gereken en az XP.
class LeagueTier {
  final String name;
  final int minXp;

  const LeagueTier({required this.name, required this.minXp});
}

/// Bir XP değerinin bulunduğu kademe ve sonraki kademeye ilerleme durumu.
class LeagueProgress {
  final LeagueTier current;

  /// Son kademedeyse `null`.
  final LeagueTier? next;

  /// Sonraki kademeye kalan XP; son kademede `0`.
  final int xpToNext;

  /// Mevcut kademe aralığında aşağı yuvarlanmış ilerleme (0–100); son
  /// kademede `100`.
  final int progressPercent;

  const LeagueProgress({
    required this.current,
    required this.next,
    required this.xpToNext,
    required this.progressPercent,
  });

  /// İlerleme çubukları (`LinearProgressIndicator`) için 0.0–1.0 değeri.
  double get fraction => progressPercent / 100;
}

/// Lig kademeleri ve XP → kademe hesabı.
abstract final class LeagueTiers {
  static const bronze = LeagueTier(name: 'Bronz Lig', minXp: 0);
  static const silver = LeagueTier(name: 'Gümüş Lig', minXp: 200);
  static const gold = LeagueTier(name: 'Altın Lig', minXp: 500);
  static const top = LeagueTier(name: 'Müsteşar Ligi', minXp: 1000);

  /// Artan `minXp` sırasıyla tüm kademeler.
  static const all = <LeagueTier>[bronze, silver, gold, top];

  /// Profilde değer yoksa kullanılan başlangıç kademesi.
  static const defaultTier = bronze;

  /// Toplam XP'nin ulaştığı en yüksek kademe (negatif XP 0 sayılır).
  static LeagueTier resolve(int totalXp) => progressFor(totalXp).current;

  /// [tier] kademesine (veya üstüne) ulaşıldı mı? Başarım rozetleri için.
  static bool hasReached(int totalXp, LeagueTier tier) =>
      _clampXp(totalXp) >= tier.minXp;

  /// Kademe + sonraki kademeye kalan XP + aralık içi ilerleme yüzdesi.
  static LeagueProgress progressFor(int totalXp) {
    final xp = _clampXp(totalXp);
    var index = 0;
    for (var i = 0; i < all.length; i++) {
      if (xp >= all[i].minXp) index = i;
    }
    final current = all[index];
    if (index == all.length - 1) {
      return LeagueProgress(
        current: current,
        next: null,
        xpToNext: 0,
        progressPercent: 100,
      );
    }
    final next = all[index + 1];
    final span = next.minXp - current.minXp;
    return LeagueProgress(
      current: current,
      next: next,
      xpToNext: next.minXp - xp,
      // Tamsayı bölmesi = floor; 199/200 XP "%100" görünmesin diye.
      progressPercent: ((xp - current.minXp) * 100) ~/ span,
    );
  }

  static int _clampXp(int totalXp) => totalXp < 0 ? 0 : totalXp;
}
