import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sinavist/core/services/ad_policy.dart';
import 'package:sinavist/core/services/ad_policy_notifier.dart';
import 'package:sinavist/shared/widgets/kadro_badge.dart';
import 'package:sinavist/core/services/ad_service.dart';
import 'package:sinavist/core/services/purchase_service.dart';
import 'package:sinavist/core/theme/app_spacing.dart';
import 'package:sinavist/core/utils/responsive_layout.dart';
import 'package:sinavist/features/auth/data/auth_notifier.dart';
import 'package:sinavist/features/profile/data/user_preferences_notifier.dart';
import 'package:sinavist/features/profile/presentation/widgets/paywall_plan_card.dart';
import 'package:sinavist/features/profile/presentation/widgets/subscription_terms_notice.dart';
import 'package:sinavist/features/stats/data/study_stats_notifier.dart';
import 'package:sinavist/shared/widgets/tactile_card.dart';
import 'package:sinavist/shared/widgets/tugrul_avatar.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

/// Sınavist PRO abonelik seçenekleri ve kota bitimi teklif ekranı (Paywall, `TASK-193`).
///
/// Telefon ve tablet için uygulama içi satın alma, abonelik geri yükleme ve
/// `quotaOffer` değerine göre balayı hediyesi / ödüllü reklam / PRO teklifi sunar.
class PaywallScreen extends ConsumerStatefulWidget {
  final String? reasonMessage;

  /// Günlük soru kotası dolduğu için açıldıysa `true` (`docs/ad_policy.md` §6.2).
  final bool isQuotaGate;

  const PaywallScreen({
    super.key,
    this.reasonMessage,
    this.isQuotaGate = false,
  });

  @override
  ConsumerState<PaywallScreen> createState() => _PaywallScreenState();
}

class _PaywallScreenState extends ConsumerState<PaywallScreen> {
  SubscriptionPlan _selectedPlan = SubscriptionPlan.yearly;
  bool _isLoading = false;
  bool _isClaimingQuota = false;
  bool _showWarmupNoticeInSession = false;
  bool _warmupNoticeChecked = false;
  Map<SubscriptionPlan, String> _localizedPrices = const {};

  @override
  void initState() {
    super.initState();
    _loadLocalizedPrices();
  }

  Future<void> _loadLocalizedPrices() async {
    final prices = await PurchaseService.fetchLocalizedPrices();
    if (!mounted || prices.isEmpty) return;
    setState(() => _localizedPrices = prices);
  }

  String _displayPriceText(SubscriptionPlan plan) {
    final livePrice = _localizedPrices[plan];
    if (livePrice == null || livePrice.isEmpty) return plan.priceText;
    switch (plan) {
      case SubscriptionPlan.monthly:
        return '$livePrice / Ay';
      case SubscriptionPlan.sixMonth:
        return '$livePrice / 6 Ay';
      case SubscriptionPlan.yearly:
        return '$livePrice / Yıl';
    }
  }

  Future<void> _showQuotaRewardCelebration({
    required int amount,
    required bool isWelcomeGift,
  }) async {
    final prefs = ref.read(userPreferencesProvider);
    final stats = ref.read(studyStatsProvider);
    final remaining = (prefs.effectiveDailyFreeLimit() -
            stats.effectiveDailySolvedCount())
        .clamp(0, prefs.effectiveDailyFreeLimit());

    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: '+$amount soru hakkı',
      barrierColor: Colors.black.withAlpha(140),
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (dialogContext, _, _) => _QuotaRewardCelebrationDialog(
        amount: amount,
        remainingQuota: remaining,
        isWelcomeGift: isWelcomeGift,
      ),
    );
  }

  Future<void> _handleClaimWelcomeGift() async {
    if (_isClaimingQuota) return;
    setState(() => _isClaimingQuota = true);
    final amount = ref.read(adPolicyProvider).config.welcomeGiftAmount;
    final ok = await ref.read(adPolicyProvider.notifier).claimWelcomeGift();
    if (!mounted) return;
    setState(() => _isClaimingQuota = false);
    if (ok) {
      await _showQuotaRewardCelebration(amount: amount, isWelcomeGift: true);
      if (!mounted) return;
      Navigator.of(context).pop();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Hoş geldiniz hediyesi şu an tanımlanamadı.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _handleWatchRewardedAd() async {
    if (_isClaimingQuota) return;
    setState(() => _isClaimingQuota = true);
    final amount = ref.read(adPolicyProvider).config.rewardAmount;
    final earned = await AdService.showRewardedAd(
      onUserEarnedReward: () {},
    );
    if (!mounted) return;
    if (!earned) {
      setState(() => _isClaimingQuota = false);
      return;
    }
    final ok = await ref.read(adPolicyProvider.notifier).claimAdReward();
    if (!mounted) return;
    setState(() => _isClaimingQuota = false);
    if (ok) {
      await _showQuotaRewardCelebration(amount: amount, isWelcomeGift: false);
      if (!mounted) return;
      Navigator.of(context).pop();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Bugünkü ödüllü reklam hakkına ulaştınız veya biraz beklemeniz gerekiyor.',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _handlePurchase() async {
    setState(() => _isLoading = true);
    final auth = ref.read(authProvider);

    final result = await PurchaseService.initiatePurchase(
      _selectedPlan,
      userId: auth.userId,
      email: auth.email,
    );

    if (!mounted) return;
    setState(() => _isLoading = false);

    if (result.isProGranted) {
      ref.read(userPreferencesProvider.notifier).upgradeToPro();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${_selectedPlan.title} aktifleşti.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      Navigator.of(context).pop();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result.errorMessage ??
                'Satın alma işlemi tamamlanamadı veya iptal edildi.',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _handleRestore() async {
    setState(() => _isLoading = true);

    final restored = await PurchaseService.restorePurchases();

    if (!mounted) return;
    setState(() => _isLoading = false);

    if (restored) {
      ref.read(userPreferencesProvider.notifier).upgradeToPro();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Sınavist PRO aboneliğiniz başarıyla doğrulandı.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      Navigator.of(context).pop();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Geri yüklenebilecek aktif bir abonelik bulunamadı.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final prefs = ref.watch(userPreferencesProvider);
    final stats = ref.watch(studyStatsProvider);
    final adPolicyState = ref.watch(adPolicyProvider);
    final decision = ref
        .read(adPolicyProvider.notifier)
        .evaluate(
          isPro: prefs.isPro,
          dailySolved: stats.effectiveDailySolvedCount(),
          dailyFreeLimit: prefs.effectiveDailyFreeLimit(),
        );

    final isQuotaContext = widget.isQuotaGate || decision.quotaExhausted;
    var effectiveOffer = isQuotaContext ? decision.quotaOffer : QuotaOffer.none;
    if (effectiveOffer == QuotaOffer.rewarded && !AdService.canRequestAds) {
      // §6.4: UMP rızası yoksa ödüllü teklif gizlenir, pro_only gösterilir.
      effectiveOffer = QuotaOffer.proOnly;
    }

    if (!_warmupNoticeChecked &&
        isQuotaContext &&
        decision.phase == AdPhase.warmup &&
        !adPolicyState.warmupNoticeSeen) {
      _warmupNoticeChecked = true;
      _showWarmupNoticeInSession = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          ref.read(adPolicyProvider.notifier).markWarmupNoticeSeen();
        }
      });
    }

    final Widget? quotaOfferSection = effectiveOffer == QuotaOffer.none
        ? null
        : _QuotaOfferCard(
            offer: effectiveOffer,
            welcomeGiftRemaining: decision.welcomeGiftRemaining,
            rewardedRemaining: decision.rewardedRemaining,
            isRewardedReady: AdService.isRewardedAdReady,
            isBusy: _isClaimingQuota || _isLoading,
            showWarmupNotice: _showWarmupNoticeInSession,
            onClaimWelcomeGift: _handleClaimWelcomeGift,
            onWatchRewardedAd: _handleWatchRewardedAd,
            onContinueTomorrow: () => Navigator.of(context).pop(),
          );

    final heroCard = TactileCard(
      backgroundColor: Color.alphaBlend(
        colorScheme.primaryContainer.withAlpha(115),
        colorScheme.surface,
      ),
      borderColor: colorScheme.tertiary,
      lipColor: colorScheme.tertiary,
      padding: const EdgeInsets.all(18),
      child: Column(
        children: [
          TugrulAvatar(
            mood: TugrulMood.pro,
            size: 92,
            ringColor: colorScheme.tertiary,
          ),
          const SizedBox(height: 12),
          KadroBadge(
            label: 'PRO Üyelik',
            icon: PhosphorIconsFill.crown,
            tone: KadroBadgeTone.tertiary,
            borderColor: colorScheme.tertiary.withAlpha(120),
          ),
          const SizedBox(height: 10),
          Text(
            'Sınırsız KPSS Hazırlığı',
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineMedium?.copyWith(
              color: colorScheme.onSurface,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Günlük soru limitine takılmadan, tüm deneme arşivine ve akıllı tekrar araçlarına erişin.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );

    final planSection = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Abonelik Paketini Seçin', style: theme.textTheme.titleMedium),
        AppSpacing.gapXs,
        ...SubscriptionPlan.values.map((plan) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: PaywallPlanCard(
              title: plan.title,
              priceText: _displayPriceText(plan),
              subText: plan.subText,
              badge: plan.badge,
              isSelected: _selectedPlan == plan,
              isRecommended: plan == SubscriptionPlan.yearly,
              onTap: () => setState(() => _selectedPlan = plan),
            ),
          );
        }),
      ],
    );

    final benefitsAndActions = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TactileCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Sınavist PRO Avantajları',
                style: theme.textTheme.titleSmall,
              ),
              const SizedBox(height: 10),
              const _ProFeatureRow(
                title: 'Sınırsız Soru Çözümü & Reklamsız',
                description: 'Günlük 30 soru limitine ve bekleme sürelerine takılmadan kesintisiz, reklamsız çalışın.',
              ),
              const _ProFeatureRow(
                title: 'Tüm Deneme Sınavı Arşivi',
                description: 'KPSS B Grubu (Lisans, Ön Lisans, Ortaöğretim) ve E-KPSS deneme simülasyonlarına eksiksiz erişim.',
              ),
              const _ProFeatureRow(
                title: 'Akıllı Yanlış Defteri Test Üretici',
                description: 'Yaptığınız yanlışlardan tek tıkla 10 veya 20 soruluk tekrar testleri üretin.',
              ),
              const _ProFeatureRow(
                title: 'Yazdırılabilir A4 Test, Optik Form & Yanlış Defteri PDF Çıktısı',
                description: 'Testleri, denemeleri ve yanlışlarınızı A4 kitapçık + optik formla yazdırın veya paylaşın.',
              ),
              const _ProFeatureRow(
                title: 'Tüm Cihazlarda Tek Üyelik',
                description: 'Hesabınızdaki PRO erişimi hem mobil uygulamada hem web\'de geçerlidir.',
              ),
              // Platforma özgü ek madde (web'de yok).
              const _ProFeatureRow(
                title: 'Çevrimdışı Soru & Deneme İndirme',
                description: 'İnternet olmayan ortamlarda test ve denemeleri cihazınızdan çözün.',
              ),
            ],
          ),
        ),
        AppSpacing.gapMd,
        FilledButton.icon(
          key: const ValueKey('paywall_cta_button'),
          onPressed: _isLoading ? null : _handlePurchase,
          icon: _isLoading
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const PhosphorIcon(PhosphorIconsFill.crown, size: 18),
          label: Text(
            _isLoading
                ? 'İşlem yapılıyor...'
                : "Sınavist PRO'ya Geç (${_displayPriceText(_selectedPlan)})",
          ),
        ),
        const SizedBox(height: 8),
        SubscriptionTermsNotice(
          plan: _selectedPlan,
          localizedPrice: _localizedPrices[_selectedPlan],
        ),
        TextButton(
          onPressed: _isLoading ? null : _handleRestore,
          child: const Text('Satın Almaları Geri Yükle'),
        ),
      ],
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Sınavist PRO')),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth >= 900;
            return ResponsiveContentWrapper(
              maxWidth: isWide ? 1040 : 720,
              padding: EdgeInsets.zero,
              child: ListView(
                padding: AppSpacing.pagePadding(context),
                children: [
                  if (quotaOfferSection != null) ...[
                    quotaOfferSection,
                    AppSpacing.gapMd,
                  ],
                  if (widget.reasonMessage != null) ...[
                    TactileCard(
                      backgroundColor: colorScheme.tertiaryContainer,
                      borderColor: colorScheme.tertiary,
                      lipColor: colorScheme.tertiary,
                      padding: const EdgeInsets.symmetric(
                        vertical: 12,
                        horizontal: 14,
                      ),
                      child: Row(
                        children: [
                          PhosphorIcon(
                            PhosphorIconsFill.crown,
                            color: colorScheme.onTertiaryContainer,
                            size: 18,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              widget.reasonMessage!,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                                color: colorScheme.onTertiaryContainer,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    AppSpacing.gapMd,
                  ],
                  if (isWide) ...[
                    heroCard,
                    AppSpacing.gapLg,
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 6, child: planSection),
                        const SizedBox(width: 24),
                        Expanded(flex: 5, child: benefitsAndActions),
                      ],
                    ),
                  ] else ...[
                    heroCard,
                    AppSpacing.gapMd,
                    planSection,
                    const SizedBox(height: 8),
                    benefitsAndActions,
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _ProFeatureRow extends StatelessWidget {
  final String title;
  final String description;

  const _ProFeatureRow({required this.title, required this.description});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PhosphorIcon(
            PhosphorIconsBold.check,
            size: 15,
            color: colorScheme.secondary,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  description,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Günlük ücretsiz soru kotası dolduğunda `quotaOffer` değerine göre sunulan
/// teklif kartı (`TASK-193`, `docs/ad_policy.md` §6.2–§6.4).
class _QuotaOfferCard extends StatelessWidget {
  final QuotaOffer offer;
  final int welcomeGiftRemaining;
  final int rewardedRemaining;
  final bool isRewardedReady;
  final bool isBusy;
  final bool showWarmupNotice;
  final VoidCallback onClaimWelcomeGift;
  final VoidCallback onWatchRewardedAd;
  final VoidCallback onContinueTomorrow;

  const _QuotaOfferCard({
    required this.offer,
    this.welcomeGiftRemaining = 0,
    required this.rewardedRemaining,
    required this.isRewardedReady,
    required this.isBusy,
    required this.showWarmupNotice,
    required this.onClaimWelcomeGift,
    required this.onWatchRewardedAd,
    required this.onContinueTomorrow,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showWarmupNotice) ...[
          TactileCard(
            key: const ValueKey('paywall_warmup_notice_card'),
            backgroundColor: cs.secondaryContainer,
            borderColor: cs.secondary,
            lipColor: cs.secondary,
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PhosphorIcon(
                  PhosphorIconsFill.info,
                  size: 18,
                  color: cs.onSecondaryContainer,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Hoş geldiniz döneminiz bitti. Sınavist\'i ücretsiz kullanmaya devam etmek için kota dolunca kısa bir reklam izleyebilir ya da PRO ile reklamsız çalışabilirsin.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: cs.onSecondaryContainer,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
          AppSpacing.gapSm,
        ],
        TactileCard(
          key: ValueKey('paywall_quota_offer_${offer.wireName}'),
          backgroundColor: offer == QuotaOffer.welcomeGift
              ? cs.secondaryContainer
              : cs.surfaceContainerLow,
          borderColor: offer == QuotaOffer.welcomeGift
              ? cs.secondary
              : cs.primary,
          lipColor: offer == QuotaOffer.welcomeGift ? cs.secondary : cs.primary,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (offer == QuotaOffer.welcomeGift) ...[
                Text(
                  'Yeni başladığınız için bugünlük hediyemiz: 20 soru daha, reklamsız.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: cs.onSecondaryContainer,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (welcomeGiftRemaining > 0) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Bugün $welcomeGiftRemaining reklamsız hediyeniz kaldı',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: cs.onSecondaryContainer,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                FilledButton.icon(
                  key: const ValueKey('paywall_welcome_gift_button'),
                  onPressed: isBusy ? null : onClaimWelcomeGift,
                  icon: const PhosphorIcon(PhosphorIconsFill.gift, size: 18),
                  label: const Text('Hediyeni al: +20 soru'),
                ),
              ] else if (offer == QuotaOffer.rewarded) ...[
                Text(
                  'Bugünkü 30 ücretsiz sorunuzu bitirdiniz. Kısa bir reklamla 20 soru daha çözebilirsiniz.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: cs.onSurface,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Bugün $rewardedRemaining hakkınız kaldı',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  key: const ValueKey('paywall_rewarded_ad_button'),
                  onPressed: (isBusy || !isRewardedReady)
                      ? null
                      : onWatchRewardedAd,
                  icon: const PhosphorIcon(
                    PhosphorIconsRegular.playCircle,
                    size: 18,
                  ),
                  label: Text(
                    isRewardedReady
                        ? 'Kısa reklam izle (+20 soru)'
                        : 'Şu an reklam bulunamadı',
                  ),
                ),
                if (!isRewardedReady) ...[
                  const SizedBox(height: 6),
                  Text(
                    'Şu an reklam bulunamadı, birazdan tekrar deneyin',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ],
                const SizedBox(height: 4),
                TextButton(
                  key: const ValueKey('paywall_continue_tomorrow_button'),
                  onPressed: isBusy ? null : onContinueTomorrow,
                  child: const Text('Yarın devam edin'),
                ),
              ] else ...[
                Text(
                  'Bugünlük ücretsiz haklarınız bitti. Yarın 30 yeni soru sizi bekliyor.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: cs.onSurface,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                TextButton(
                  key: const ValueKey('paywall_continue_tomorrow_button'),
                  onPressed: isBusy ? null : onContinueTomorrow,
                  child: const Text('Yarın devam edin'),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Ödüllü reklam veya hoş geldin hediyesi sonrası `+20 soru hakkı` kutlama animasyonu.
class _QuotaRewardCelebrationDialog extends StatefulWidget {
  final int amount;
  final int remainingQuota;
  final bool isWelcomeGift;

  const _QuotaRewardCelebrationDialog({
    required this.amount,
    required this.remainingQuota,
    required this.isWelcomeGift,
  });

  @override
  State<_QuotaRewardCelebrationDialog> createState() =>
      _QuotaRewardCelebrationDialogState();
}

class _QuotaRewardCelebrationDialogState
    extends State<_QuotaRewardCelebrationDialog>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _cardScale;
  late final Animation<double> _cardOpacity;
  late final Animation<double> _ringScale;
  late final Animation<double> _ringOpacity;
  late final Animation<int> _countAnim;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1650),
    );

    _cardScale = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(
          begin: 0.55,
          end: 1.0,
        ).chain(CurveTween(curve: Curves.elasticOut)),
        weight: 38,
      ),
      TweenSequenceItem(tween: ConstantTween<double>(1.0), weight: 47),
      TweenSequenceItem(
        tween: Tween<double>(
          begin: 1.0,
          end: 0.92,
        ).chain(CurveTween(curve: Curves.easeIn)),
        weight: 15,
      ),
    ]).animate(_controller);

    _cardOpacity = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(
          begin: 0.0,
          end: 1.0,
        ).chain(CurveTween(curve: Curves.easeOut)),
        weight: 14,
      ),
      TweenSequenceItem(tween: ConstantTween<double>(1.0), weight: 71),
      TweenSequenceItem(
        tween: Tween<double>(
          begin: 1.0,
          end: 0.0,
        ).chain(CurveTween(curve: Curves.easeIn)),
        weight: 15,
      ),
    ]).animate(_controller);

    _ringScale = Tween<double>(begin: 0.65, end: 1.55).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.05, 0.55, curve: Curves.easeOutCubic),
      ),
    );

    _ringOpacity = Tween<double>(begin: 0.75, end: 0.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.05, 0.55, curve: Curves.easeOut),
      ),
    );

    _countAnim = IntTween(begin: 0, end: widget.amount).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.08, 0.42, curve: Curves.easeOutCubic),
      ),
    );

    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        Navigator.of(context).maybePop();
      }
    });
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => Navigator.of(context).maybePop(),
      child: Center(
        child: Material(
          color: Colors.transparent,
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              return Opacity(
                opacity: _cardOpacity.value,
                child: Transform.scale(
                  scale: _cardScale.value,
                  child: Container(
                    key: const ValueKey('quota_reward_celebration_dialog'),
                    width: 276,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 26,
                    ),
                    decoration: BoxDecoration(
                      color: cs.surface,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: cs.secondary, width: 2),
                      boxShadow: [
                        BoxShadow(
                          color: cs.secondary.withAlpha(75),
                          blurRadius: 28,
                          spreadRadius: 2,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 84,
                          height: 84,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              Transform.scale(
                                scale: _ringScale.value,
                                child: Opacity(
                                  opacity: _ringOpacity.value,
                                  child: Container(
                                    width: 68,
                                    height: 68,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: cs.secondary,
                                        width: 3,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              Container(
                                width: 68,
                                height: 68,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: cs.secondaryContainer,
                                  border: Border.all(
                                    color: cs.secondary,
                                    width: 2,
                                  ),
                                ),
                                child: Center(
                                  child: PhosphorIcon(
                                    widget.isWelcomeGift
                                        ? PhosphorIconsFill.gift
                                        : PhosphorIconsFill.lightning,
                                    size: 34,
                                    color: cs.secondary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          '+${_countAnim.value}',
                          style: theme.textTheme.displaySmall?.copyWith(
                            color: cs.secondary,
                            fontWeight: FontWeight.w800,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          widget.isWelcomeGift
                              ? 'Soru Hediyesi Eklendi!'
                              : 'Soru Hakkı Kazandınız!',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: cs.onSurface,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Kalan soru hakkınız: ${widget.remainingQuota}',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: cs.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
