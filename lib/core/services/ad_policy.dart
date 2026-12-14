import 'dart:math' as math;

/// Kademeli reklam politikasının kullanıcı yaşam döngüsü fazları (`TASK-193`, `docs/ad_policy.md` §5).
///
/// Angular/Web Karşılığı: `src/domain/ad-policy.ts` içindeki `AdPhase` tür birliği.
enum AdPhase {
  pro,
  honeymoon,
  warmup,
  regular,
  mature;

  /// Ortak JSON/fixture sözleşmesindeki kablo adı.
  String get wireName => name;
}

/// Günlük ücretsiz kota dolduğunda kullanıcıya sunulacak teklif (`docs/ad_policy.md` §6.2).
///
/// Angular/Web Karşılığı: `src/domain/ad-policy.ts` içindeki `QuotaOffer` tür birliği.
enum QuotaOffer {
  none('none'),
  welcomeGift('welcome_gift'),
  rewarded('rewarded'),
  proOnly('pro_only');

  const QuotaOffer(this.wireName);

  /// Ortak JSON/fixture sözleşmesindeki kablo adı (`welcome_gift`, `pro_only` vb.).
  final String wireName;
}

/// Düzenli (`regular`) ve Olgun (`mature`) fazların geçiş reklamı eşikleri.
class AdPhaseInterstitialConfig {
  final int minActiveDays;
  final int minTenureDays;
  final int dailyCap;
  final int minGapMinutes;
  final int everyNQuizzes;

  const AdPhaseInterstitialConfig({
    required this.minActiveDays,
    required this.minTenureDays,
    required this.dailyCap,
    required this.minGapMinutes,
    required this.everyNQuizzes,
  });

  factory AdPhaseInterstitialConfig.fromJson(
    Map<String, dynamic>? json, {
    required AdPhaseInterstitialConfig fallback,
  }) {
    if (json == null) return fallback;
    return AdPhaseInterstitialConfig(
      minActiveDays: _readInt(json['min_active_days'], fallback.minActiveDays),
      minTenureDays: _readInt(json['min_tenure_days'], fallback.minTenureDays),
      dailyCap: _readInt(json['daily_cap'], fallback.dailyCap),
      minGapMinutes: _readInt(json['min_gap_minutes'], fallback.minGapMinutes),
      everyNQuizzes: _readInt(json['every_n_quizzes'], fallback.everyNQuizzes),
    );
  }

  Map<String, dynamic> toJson() => {
    'min_active_days': minActiveDays,
    'min_tenure_days': minTenureDays,
    'daily_cap': dailyCap,
    'min_gap_minutes': minGapMinutes,
    'every_n_quizzes': everyNQuizzes,
  };
}

/// `app_config.ad_policy` sunucu yapılandırmasının saf Dart modeli (`docs/ad_policy.md` §10.1).
///
/// Sunucudan okunamazsa [AdPolicyConfig.defaults] kullanılır; bu sabit
/// `docs/parity_fixtures/ad_policy.json` içindeki `default_config` ile birebir aynıdır.
class AdPolicyConfig {
  final int version;
  final bool enabled;
  final int baseDailyFreeLimit;
  final int rewardAmount;
  final int rewardedDailyCap;
  final int rewardedMinIntervalSeconds;
  final int honeymoonActiveDays;
  final int welcomeGiftAmount;
  final int welcomeGiftDailyCap;
  final bool interstitialsEnabled;
  final int interstitialRolloutPercent;
  final AdPhaseInterstitialConfig regular;
  final AdPhaseInterstitialConfig mature;
  final List<String> interstitialQuizKinds;
  final int minQuizAnswered;
  final double toughResultAccuracy;
  final int rewardedInterstitialCooldownMinutes;
  final int lapseInactiveDays;
  final int winbackDays;
  final int proGraceDays;

  const AdPolicyConfig({
    required this.version,
    required this.enabled,
    required this.baseDailyFreeLimit,
    required this.rewardAmount,
    required this.rewardedDailyCap,
    required this.rewardedMinIntervalSeconds,
    required this.honeymoonActiveDays,
    required this.welcomeGiftAmount,
    this.welcomeGiftDailyCap = 3,
    required this.interstitialsEnabled,
    required this.interstitialRolloutPercent,
    required this.regular,
    required this.mature,
    required this.interstitialQuizKinds,
    required this.minQuizAnswered,
    required this.toughResultAccuracy,
    required this.rewardedInterstitialCooldownMinutes,
    required this.lapseInactiveDays,
    required this.winbackDays,
    required this.proGraceDays,
  });

  /// `docs/ad_policy.md` §10.1 varsayılan yapılandırması.
  static const AdPolicyConfig defaults = AdPolicyConfig(
    version: 1,
    enabled: true,
    baseDailyFreeLimit: 30,
    rewardAmount: 20,
    rewardedDailyCap: 5,
    rewardedMinIntervalSeconds: 60,
    honeymoonActiveDays: 3,
    welcomeGiftAmount: 20,
    welcomeGiftDailyCap: 3,
    interstitialsEnabled: false,
    interstitialRolloutPercent: 0,
    regular: AdPhaseInterstitialConfig(
      minActiveDays: 11,
      minTenureDays: 14,
      dailyCap: 2,
      minGapMinutes: 20,
      everyNQuizzes: 3,
    ),
    mature: AdPhaseInterstitialConfig(
      minActiveDays: 25,
      minTenureDays: 30,
      dailyCap: 4,
      minGapMinutes: 10,
      everyNQuizzes: 2,
    ),
    interstitialQuizKinds: ['topic_test', 'mistake_review', 'branch_mock'],
    minQuizAnswered: 10,
    toughResultAccuracy: 0.4,
    rewardedInterstitialCooldownMinutes: 30,
    lapseInactiveDays: 7,
    winbackDays: 2,
    proGraceDays: 7,
  );

  /// Sunucu veya fixture JSON nesnesini varsayılanların üzerine güvenle birleştirir.
  factory AdPolicyConfig.fromJson(
    Map<String, dynamic>? json, {
    AdPolicyConfig base = defaults,
  }) {
    if (json == null) return base;
    final rawKinds = json['interstitial_quiz_kinds'];
    final kinds = rawKinds is List
        ? rawKinds.whereType<String>().toList(growable: false)
        : base.interstitialQuizKinds;

    return AdPolicyConfig(
      version: _readInt(json['version'], base.version),
      enabled: _readBool(json['enabled'], base.enabled),
      baseDailyFreeLimit: _readInt(
        json['base_daily_free_limit'],
        base.baseDailyFreeLimit,
      ),
      rewardAmount: _readInt(json['reward_amount'], base.rewardAmount),
      rewardedDailyCap: _readInt(
        json['rewarded_daily_cap'],
        base.rewardedDailyCap,
      ),
      rewardedMinIntervalSeconds: _readInt(
        json['rewarded_min_interval_seconds'],
        base.rewardedMinIntervalSeconds,
      ),
      honeymoonActiveDays: _readInt(
        json['honeymoon_active_days'],
        base.honeymoonActiveDays,
      ),
      welcomeGiftAmount: _readInt(
        json['welcome_gift_amount'],
        base.welcomeGiftAmount,
      ),
      welcomeGiftDailyCap: math.max(
        1,
        _readInt(json['welcome_gift_daily_cap'], base.welcomeGiftDailyCap),
      ),
      interstitialsEnabled: _readBool(
        json['interstitials_enabled'],
        base.interstitialsEnabled,
      ),
      interstitialRolloutPercent: _readInt(
        json['interstitial_rollout_percent'],
        base.interstitialRolloutPercent,
      ),
      regular: AdPhaseInterstitialConfig.fromJson(
        _asMap(json['regular']),
        fallback: base.regular,
      ),
      mature: AdPhaseInterstitialConfig.fromJson(
        _asMap(json['mature']),
        fallback: base.mature,
      ),
      interstitialQuizKinds: kinds,
      minQuizAnswered: _readInt(
        json['min_quiz_answered'],
        base.minQuizAnswered,
      ),
      toughResultAccuracy: _readDouble(
        json['tough_result_accuracy'],
        base.toughResultAccuracy,
      ),
      rewardedInterstitialCooldownMinutes: _readInt(
        json['rewarded_interstitial_cooldown_minutes'],
        base.rewardedInterstitialCooldownMinutes,
      ),
      lapseInactiveDays: _readInt(
        json['lapse_inactive_days'],
        base.lapseInactiveDays,
      ),
      winbackDays: _readInt(json['winback_days'], base.winbackDays),
      proGraceDays: _readInt(json['pro_grace_days'], base.proGraceDays),
    );
  }

  Map<String, dynamic> toJson() => {
    'version': version,
    'enabled': enabled,
    'base_daily_free_limit': baseDailyFreeLimit,
    'reward_amount': rewardAmount,
    'rewarded_daily_cap': rewardedDailyCap,
    'rewarded_min_interval_seconds': rewardedMinIntervalSeconds,
    'honeymoon_active_days': honeymoonActiveDays,
    'welcome_gift_amount': welcomeGiftAmount,
    'welcome_gift_daily_cap': welcomeGiftDailyCap,
    'interstitials_enabled': interstitialsEnabled,
    'interstitial_rollout_percent': interstitialRolloutPercent,
    'regular': regular.toJson(),
    'mature': mature.toJson(),
    'interstitial_quiz_kinds': List<String>.from(interstitialQuizKinds),
    'min_quiz_answered': minQuizAnswered,
    'tough_result_accuracy': toughResultAccuracy,
    'rewarded_interstitial_cooldown_minutes':
        rewardedInterstitialCooldownMinutes,
    'lapse_inactive_days': lapseInactiveDays,
    'winback_days': winbackDays,
    'pro_grace_days': proGraceDays,
  };
}

/// Son tamamlanan testin geçiş reklamı kararı için özeti.
class AdPolicyLastQuiz {
  /// `topic_test` | `mistake_review` | `branch_mock` | `mock_exam` | `lesson_check`
  final String kind;
  final int answered;
  final int correct;

  const AdPolicyLastQuiz({
    required this.kind,
    required this.answered,
    required this.correct,
  });

  factory AdPolicyLastQuiz.fromJson(Map<String, dynamic> json) =>
      AdPolicyLastQuiz(
        kind: (json['kind'] as String?) ?? '',
        answered: _readInt(json['answered'], 0),
        correct: _readInt(json['correct'], 0),
      );
}

/// Saf karar fonksiyonunun ([resolveAdPolicy]) girdisi (`docs/ad_policy.md` §11).
///
/// Ağ, saat veya depolama bağımlılığı yoktur; `today` ve dakika farkları dışarıdan verilir.
class AdPolicyInput {
  final bool isPro;
  final String today;
  final int activeDays;
  final String firstActiveDate;
  final String? lapseReturnDate;
  final String? proExpiredDate;
  final int bucket;
  final int dailySolved;
  final int dailyFreeLimit;
  final bool welcomeGiftClaimedToday;
  final int? welcomeGiftCountToday;
  final int rewardedToday;
  final int interstitialsToday;
  final double? minutesSinceLastInterstitial;
  final double? minutesSinceLastRewarded;
  final int quizzesToday;
  final int quizzesSinceLastInterstitial;
  final AdPolicyLastQuiz? lastQuiz;

  const AdPolicyInput({
    required this.isPro,
    required this.today,
    required this.activeDays,
    required this.firstActiveDate,
    this.lapseReturnDate,
    this.proExpiredDate,
    required this.bucket,
    required this.dailySolved,
    required this.dailyFreeLimit,
    required this.welcomeGiftClaimedToday,
    this.welcomeGiftCountToday,
    required this.rewardedToday,
    required this.interstitialsToday,
    this.minutesSinceLastInterstitial,
    this.minutesSinceLastRewarded,
    required this.quizzesToday,
    required this.quizzesSinceLastInterstitial,
    this.lastQuiz,
  });

  factory AdPolicyInput.fromJson(Map<String, dynamic> json) {
    final lastQuizMap = _asMap(json['lastQuiz']);
    return AdPolicyInput(
      isPro: _readBool(json['isPro'], false),
      today: (json['today'] as String?) ?? '',
      activeDays: _readInt(json['activeDays'], 0),
      firstActiveDate: (json['firstActiveDate'] as String?) ?? '',
      lapseReturnDate: json['lapseReturnDate'] as String?,
      proExpiredDate: json['proExpiredDate'] as String?,
      bucket: _readInt(json['bucket'], 0),
      dailySolved: _readInt(json['dailySolved'], 0),
      dailyFreeLimit: _readInt(json['dailyFreeLimit'], 30),
      welcomeGiftClaimedToday: _readBool(
        json['welcomeGiftClaimedToday'],
        false,
      ),
      welcomeGiftCountToday: json.containsKey('welcomeGiftCountToday')
          ? _readInt(json['welcomeGiftCountToday'], 0)
          : null,
      rewardedToday: _readInt(json['rewardedToday'], 0),
      interstitialsToday: _readInt(json['interstitialsToday'], 0),
      minutesSinceLastInterstitial: _readNullableDouble(
        json['minutesSinceLastInterstitial'],
      ),
      minutesSinceLastRewarded: _readNullableDouble(
        json['minutesSinceLastRewarded'],
      ),
      quizzesToday: _readInt(json['quizzesToday'], 0),
      quizzesSinceLastInterstitial: _readInt(
        json['quizzesSinceLastInterstitial'],
        0,
      ),
      lastQuiz: lastQuizMap == null
          ? null
          : AdPolicyLastQuiz.fromJson(lastQuizMap),
    );
  }
}

/// Saf karar fonksiyonunun çıktısı (`docs/ad_policy.md` §11).
class AdPolicyDecision {
  final AdPhase phase;
  final bool quotaExhausted;
  final QuotaOffer quotaOffer;
  final int welcomeGiftRemaining;
  final int rewardedRemaining;
  final bool interstitialShow;
  final String interstitialReason;

  const AdPolicyDecision({
    required this.phase,
    required this.quotaExhausted,
    required this.quotaOffer,
    this.welcomeGiftRemaining = 0,
    required this.rewardedRemaining,
    required this.interstitialShow,
    required this.interstitialReason,
  });
}

/// İki `YYYY-MM-DD` Türkiye tarihi arasındaki gün farkını (`b - a`) UTC takviminde hesaplar.
int daysBetweenYmd(String a, String b) {
  final da = _parseYmdUtc(a);
  final db = _parseYmdUtc(b);
  if (da == null || db == null) return 0;
  return db.difference(da).inDays;
}

/// Kullanıcı yaşam döngüsü fazını hesaplar (`docs/ad_policy.md` §11 `resolvePhase`).
AdPhase resolveAdPhase(
  AdPolicyInput s, [
  AdPolicyConfig c = AdPolicyConfig.defaults,
]) {
  if (s.isPro) return AdPhase.pro;
  final tenure = daysBetweenYmd(s.firstActiveDate, s.today);
  if (s.activeDays <= c.honeymoonActiveDays) return AdPhase.honeymoon;
  if (s.activeDays >= c.mature.minActiveDays &&
      tenure >= c.mature.minTenureDays) {
    return AdPhase.mature;
  }
  if (s.activeDays >= c.regular.minActiveDays &&
      tenure >= c.regular.minTenureDays) {
    return AdPhase.regular;
  }
  return AdPhase.warmup;
}

/// Kademeli reklam politikasının dışa açılan tek karar noktası (`docs/ad_policy.md` §11).
///
/// Mobil ve webde aynı girdi ve yapılandırma ile birebir aynı sonucu üretir.
AdPolicyDecision resolveAdPolicy(
  AdPolicyInput s, [
  AdPolicyConfig c = AdPolicyConfig.defaults,
]) {
  final phase = resolveAdPhase(s, c);

  // Kota kararı
  late final bool quotaExhausted;
  late final QuotaOffer quotaOffer;
  late final int welcomeGiftRemaining;
  late final int rewardedRemaining;
  if (phase == AdPhase.pro) {
    quotaExhausted = false;
    quotaOffer = QuotaOffer.none;
    welcomeGiftRemaining = 0;
    rewardedRemaining = 0;
  } else {
    quotaExhausted = s.dailySolved >= s.dailyFreeLimit;
    final giftCap = math.max(1, c.welcomeGiftDailyCap);
    final giftUsed = s.welcomeGiftCountToday ??
        (s.welcomeGiftClaimedToday ? giftCap : 0);
    welcomeGiftRemaining = phase == AdPhase.honeymoon
        ? math.max(0, giftCap - giftUsed)
        : 0;
    rewardedRemaining = c.enabled
        ? math.max(0, c.rewardedDailyCap - s.rewardedToday)
        : 0;
    if (quotaExhausted) {
      if (phase == AdPhase.honeymoon && welcomeGiftRemaining > 0) {
        quotaOffer = QuotaOffer.welcomeGift;
      } else if (rewardedRemaining > 0) {
        quotaOffer = QuotaOffer.rewarded;
      } else {
        quotaOffer = QuotaOffer.proOnly;
      }
    } else {
      quotaOffer = QuotaOffer.none;
    }
  }

  // Geçiş reklamı kararı (§7.3 kural sırası 1..14)
  final interstitial = _resolveInterstitial(s, c, phase);

  return AdPolicyDecision(
    phase: phase,
    quotaExhausted: quotaExhausted,
    quotaOffer: quotaOffer,
    welcomeGiftRemaining: welcomeGiftRemaining,
    rewardedRemaining: rewardedRemaining,
    interstitialShow: interstitial.$1,
    interstitialReason: interstitial.$2,
  );
}

(bool, String) _resolveInterstitial(
  AdPolicyInput s,
  AdPolicyConfig c,
  AdPhase phase,
) {
  if (phase == AdPhase.pro) return const (false, 'pro');
  if (!c.enabled || !c.interstitialsEnabled) return const (false, 'disabled');
  if (s.bucket >= c.interstitialRolloutPercent) {
    return const (false, 'rollout');
  }
  if (phase == AdPhase.honeymoon || phase == AdPhase.warmup) {
    return const (false, 'phase');
  }
  if (s.lapseReturnDate != null &&
      s.lapseReturnDate!.isNotEmpty &&
      daysBetweenYmd(s.lapseReturnDate!, s.today) < c.winbackDays) {
    return const (false, 'winback');
  }
  if (s.proExpiredDate != null &&
      s.proExpiredDate!.isNotEmpty &&
      daysBetweenYmd(s.proExpiredDate!, s.today) < c.proGraceDays) {
    return const (false, 'pro_grace');
  }
  final q = s.lastQuiz;
  if (q == null || !c.interstitialQuizKinds.contains(q.kind)) {
    return const (false, 'placement');
  }
  if (q.answered < c.minQuizAnswered) return const (false, 'short_quiz');
  if (s.quizzesToday <= 1) return const (false, 'first_quiz_of_day');
  if (q.correct / q.answered < c.toughResultAccuracy) {
    return const (false, 'tough_result');
  }
  if (s.minutesSinceLastRewarded != null &&
      s.minutesSinceLastRewarded! < c.rewardedInterstitialCooldownMinutes) {
    return const (false, 'rewarded_cooldown');
  }
  final p = phase == AdPhase.mature ? c.mature : c.regular;
  if (s.interstitialsToday >= p.dailyCap) return const (false, 'daily_cap');
  if (s.minutesSinceLastInterstitial != null &&
      s.minutesSinceLastInterstitial! < p.minGapMinutes) {
    return const (false, 'cooldown');
  }
  if (s.quizzesSinceLastInterstitial < p.everyNQuizzes) {
    return const (false, 'every_n');
  }
  return const (true, 'ok');
}

/// `public.user_ad_state` satırının istemci tarafı saf Dart modeli (`docs/ad_policy.md` §10.2).
///
/// Hem oturumlu kullanıcıda (Supabase `get_sync_bundle` ve RPC yanıtları) hem de
/// misafir kullanıcıda (`LocalStorageService`) aynı alan adlarıyla saklanır.
class UserAdState {
  final String? firstActiveDate;
  final int activeDays;
  final String? lastActiveDate;
  final String? lapseReturnDate;
  final String? proExpiredDate;
  final int bucket;
  final String? adDay;
  final bool welcomeGiftClaimed;
  final int welcomeGiftCount;
  final int rewardedToday;
  final DateTime? lastRewardedAt;
  final int interstitialsToday;
  final DateTime? lastInterstitialAt;
  final int quizzesToday;
  final int quizzesSinceLastInterstitial;

  const UserAdState({
    this.firstActiveDate,
    this.activeDays = 0,
    this.lastActiveDate,
    this.lapseReturnDate,
    this.proExpiredDate,
    this.bucket = 0,
    this.adDay,
    this.welcomeGiftClaimed = false,
    this.welcomeGiftCount = 0,
    this.rewardedToday = 0,
    this.lastRewardedAt,
    this.interstitialsToday = 0,
    this.lastInterstitialAt,
    this.quizzesToday = 0,
    this.quizzesSinceLastInterstitial = 0,
  });

  static const UserAdState empty = UserAdState();

  factory UserAdState.fromJson(Map<String, dynamic>? json) {
    if (json == null) return empty;
    return UserAdState(
      firstActiveDate: _readDateString(json['first_active_date']),
      activeDays: math.max(0, _readInt(json['active_days'], 0)),
      lastActiveDate: _readDateString(json['last_active_date']),
      lapseReturnDate: _readDateString(json['lapse_return_date']),
      proExpiredDate: _readDateString(json['pro_expired_date']),
      bucket: _readInt(json['bucket'], 0).clamp(0, 99),
      adDay: _readDateString(json['ad_day']),
      welcomeGiftClaimed: _readBool(json['welcome_gift_claimed'], false),
      welcomeGiftCount: math.max(
        0,
        json.containsKey('welcome_gift_count')
            ? _readInt(json['welcome_gift_count'], 0)
            : (_readBool(json['welcome_gift_claimed'], false) ? 1 : 0),
      ),
      rewardedToday: math.max(0, _readInt(json['rewarded_today'], 0)),
      lastRewardedAt: _readDateTime(json['last_rewarded_at']),
      interstitialsToday: math.max(0, _readInt(json['interstitials_today'], 0)),
      lastInterstitialAt: _readDateTime(json['last_interstitial_at']),
      quizzesToday: math.max(0, _readInt(json['quizzes_today'], 0)),
      quizzesSinceLastInterstitial: math.max(
        0,
        _readInt(json['quizzes_since_last_interstitial'], 0),
      ),
    );
  }

  Map<String, dynamic> toJson() => {
    'first_active_date': firstActiveDate,
    'active_days': activeDays,
    'last_active_date': lastActiveDate,
    'lapse_return_date': lapseReturnDate,
    'pro_expired_date': proExpiredDate,
    'bucket': bucket,
    'ad_day': adDay,
    'welcome_gift_claimed': welcomeGiftClaimed,
    'welcome_gift_count': welcomeGiftCount,
    'rewarded_today': rewardedToday,
    'last_rewarded_at': lastRewardedAt?.toUtc().toIso8601String(),
    'interstitials_today': interstitialsToday,
    'last_interstitial_at': lastInterstitialAt?.toUtc().toIso8601String(),
    'quizzes_today': quizzesToday,
    'quizzes_since_last_interstitial': quizzesSinceLastInterstitial,
  };

  /// Günlük sayaçları `todayYmd` gününe göre normalize eder (`ad_day != today` ise sıfırlar).
  /// `quizzesSinceLastInterstitial` günle SIFIRLANMAZ.
  UserAdState normalizedForDay(String todayYmd) {
    if (adDay == todayYmd) return this;
    return copyWith(
      adDay: todayYmd,
      welcomeGiftClaimed: false,
      welcomeGiftCount: 0,
      rewardedToday: 0,
      interstitialsToday: 0,
      quizzesToday: 0,
    );
  }

  /// Sunucudaki `ad_today_free_limit` ile aynı tek günlük ücretsiz soru limiti formülü.
  int computeTodayFreeLimit(String todayYmd, AdPolicyConfig config) {
    if (adDay != todayYmd) return config.baseDailyFreeLimit;
    final giftCount = math.max(
      math.max(0, welcomeGiftCount),
      welcomeGiftClaimed ? 1 : 0,
    );
    return config.baseDailyFreeLimit +
        (giftCount * config.welcomeGiftAmount) +
        (math.max(0, rewardedToday) * config.rewardAmount);
  }

  /// Misafir veya çevrimdışı test kaydında yerel reklam durumunu sunucu kuralıyla günceller.
  UserAdState recordQuizLocally({
    required String todayYmd,
    required int answered,
    required String? quizKind,
    required AdPolicyConfig config,
  }) {
    if (answered < 1) return normalizedForDay(todayYmd);
    final base = normalizedForDay(todayYmd);
    final nextFirst = base.firstActiveDate ?? todayYmd;
    var nextActiveDays = base.activeDays;
    var nextLapseReturn = base.lapseReturnDate;

    if (base.lastActiveDate != todayYmd) {
      nextActiveDays = base.activeDays + 1;
      if (base.lastActiveDate != null &&
          daysBetweenYmd(base.lastActiveDate!, todayYmd) >=
              config.lapseInactiveDays + 1) {
        nextLapseReturn = todayYmd;
      }
    }

    final eligibleForInterstitial =
        quizKind != null &&
        config.interstitialQuizKinds.contains(quizKind) &&
        answered >= config.minQuizAnswered;

    return base.copyWith(
      firstActiveDate: nextFirst,
      activeDays: nextActiveDays,
      lastActiveDate: todayYmd,
      lapseReturnDate: nextLapseReturn,
      quizzesToday: base.quizzesToday + 1,
      quizzesSinceLastInterstitial:
          base.quizzesSinceLastInterstitial + (eligibleForInterstitial ? 1 : 0),
    );
  }

  /// İki durumu (ör. cihaz yüksek su işareti veya misafir aktarımı) güvenli yönde birleştirir.
  UserAdState mergeWithDeviceWatermark(DeviceAdWatermark watermark) {
    final mergedActiveDays = math.max(activeDays, watermark.activeDays);
    final mergedFirst = _minYmd(firstActiveDate, watermark.firstActiveDate);
    return copyWith(activeDays: mergedActiveDays, firstActiveDate: mergedFirst);
  }

  /// Karar fonksiyonuna verilecek [AdPolicyInput] nesnesini üretir.
  ///
  /// `minutesSince*` değerleri cihaz saatinden değil, sunucudan gelen
  /// [lastRewardedAt] / [lastInterstitialAt] zaman damgalarıyla [nowUtc] farkından hesaplanır.
  AdPolicyInput toPolicyInput({
    required bool isPro,
    required String todayYmd,
    required DateTime nowUtc,
    required int dailySolved,
    required int dailyFreeLimit,
    required DeviceAdWatermark deviceWatermark,
    AdPolicyLastQuiz? lastQuiz,
  }) {
    final normalized = normalizedForDay(todayYmd);
    final effectiveActiveDays = math.max(
      normalized.activeDays,
      deviceWatermark.activeDays,
    );
    final effectiveFirstDate =
        _minYmd(normalized.firstActiveDate, deviceWatermark.firstActiveDate) ??
        todayYmd;

    double? minutesSince(DateTime? ts) {
      if (ts == null) return null;
      final diffSeconds = nowUtc.difference(ts.toUtc()).inSeconds;
      if (diffSeconds < 0) return 0;
      return diffSeconds / 60.0;
    }

    return AdPolicyInput(
      isPro: isPro,
      today: todayYmd,
      activeDays: effectiveActiveDays,
      firstActiveDate: effectiveFirstDate,
      lapseReturnDate: normalized.lapseReturnDate,
      proExpiredDate: normalized.proExpiredDate,
      bucket: normalized.bucket,
      dailySolved: dailySolved,
      dailyFreeLimit: dailyFreeLimit,
      welcomeGiftClaimedToday: normalized.welcomeGiftClaimed,
      welcomeGiftCountToday: normalized.welcomeGiftCount,
      rewardedToday: normalized.rewardedToday,
      interstitialsToday: normalized.interstitialsToday,
      minutesSinceLastInterstitial: minutesSince(normalized.lastInterstitialAt),
      minutesSinceLastRewarded: minutesSince(normalized.lastRewardedAt),
      quizzesToday: normalized.quizzesToday,
      quizzesSinceLastInterstitial: normalized.quizzesSinceLastInterstitial,
      lastQuiz: lastQuiz,
    );
  }

  UserAdState copyWith({
    String? firstActiveDate,
    int? activeDays,
    String? lastActiveDate,
    String? lapseReturnDate,
    String? proExpiredDate,
    int? bucket,
    String? adDay,
    bool? welcomeGiftClaimed,
    int? welcomeGiftCount,
    int? rewardedToday,
    DateTime? lastRewardedAt,
    int? interstitialsToday,
    DateTime? lastInterstitialAt,
    int? quizzesToday,
    int? quizzesSinceLastInterstitial,
  }) => UserAdState(
    firstActiveDate: firstActiveDate ?? this.firstActiveDate,
    activeDays: activeDays ?? this.activeDays,
    lastActiveDate: lastActiveDate ?? this.lastActiveDate,
    lapseReturnDate: lapseReturnDate ?? this.lapseReturnDate,
    proExpiredDate: proExpiredDate ?? this.proExpiredDate,
    bucket: bucket ?? this.bucket,
    adDay: adDay ?? this.adDay,
    welcomeGiftClaimed: welcomeGiftClaimed ?? this.welcomeGiftClaimed,
    welcomeGiftCount: welcomeGiftCount ?? this.welcomeGiftCount,
    rewardedToday: rewardedToday ?? this.rewardedToday,
    lastRewardedAt: lastRewardedAt ?? this.lastRewardedAt,
    interstitialsToday: interstitialsToday ?? this.interstitialsToday,
    lastInterstitialAt: lastInterstitialAt ?? this.lastInterstitialAt,
    quizzesToday: quizzesToday ?? this.quizzesToday,
    quizzesSinceLastInterstitial:
        quizzesSinceLastInterstitial ?? this.quizzesSinceLastInterstitial,
  );
}

/// Cihaz düzeyinde yüksek su işareti (`sinavist_device_ad_state`, `docs/ad_policy.md` §8.4).
///
/// Yeni hesap açarak veya oturumu kapatıp açarak balayını yeniden başlatmayı önler.
class DeviceAdWatermark {
  final int activeDays;
  final String? firstActiveDate;

  const DeviceAdWatermark({this.activeDays = 0, this.firstActiveDate});

  static const DeviceAdWatermark empty = DeviceAdWatermark();

  factory DeviceAdWatermark.fromJson(Map<String, dynamic>? json) {
    if (json == null) return empty;
    return DeviceAdWatermark(
      activeDays: math.max(0, _readInt(json['active_days'], 0)),
      firstActiveDate: _readDateString(json['first_active_date']),
    );
  }

  Map<String, dynamic> toJson() => {
    'active_days': activeDays,
    'first_active_date': firstActiveDate,
  };

  /// Cihaz işaretini verilen kullanıcı durumuyla yalnızca ileri yönde (monotonik) günceller.
  DeviceAdWatermark absorb(UserAdState state) => DeviceAdWatermark(
    activeDays: math.max(activeDays, state.activeDays),
    firstActiveDate: _minYmd(firstActiveDate, state.firstActiveDate),
  );
}

DateTime? _parseYmdUtc(String raw) {
  final trimmed = raw.trim();
  if (trimmed.length < 10) return null;
  final parts = trimmed.substring(0, 10).split('-');
  if (parts.length != 3) return null;
  final y = int.tryParse(parts[0]);
  final m = int.tryParse(parts[1]);
  final d = int.tryParse(parts[2]);
  if (y == null || m == null || d == null) return null;
  return DateTime.utc(y, m, d);
}

String? _minYmd(String? a, String? b) {
  if (a == null || a.isEmpty) return (b == null || b.isEmpty) ? null : b;
  if (b == null || b.isEmpty) return a;
  return a.compareTo(b) <= 0 ? a : b;
}

String? _readDateString(Object? value) {
  if (value is! String) return null;
  final trimmed = value.trim();
  if (trimmed.length < 10) return null;
  return trimmed.substring(0, 10);
}

DateTime? _readDateTime(Object? value) {
  if (value is! String || value.trim().isEmpty) return null;
  return DateTime.tryParse(value.trim())?.toUtc();
}

Map<String, dynamic>? _asMap(Object? value) =>
    value is Map ? Map<String, dynamic>.from(value) : null;

int _readInt(Object? value, int fallback) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value) ?? fallback;
  return fallback;
}

double _readDouble(Object? value, double fallback) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value) ?? fallback;
  return fallback;
}

double? _readNullableDouble(Object? value) {
  if (value == null) return null;
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value);
  return null;
}

bool _readBool(Object? value, bool fallback) {
  if (value is bool) return value;
  return fallback;
}
