import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sinavist/core/theme/app_spacing.dart';
import 'package:sinavist/core/utils/responsive_layout.dart';
import 'package:sinavist/features/lessons/data/curriculum_registry.dart';
import 'package:sinavist/features/map_practice/data/map_practice_repository.dart';
import 'package:sinavist/features/map_practice/data/models/map_challenge.dart';
import 'package:sinavist/features/map_practice/presentation/map_challenge_screen.dart';
import 'package:sinavist/shared/widgets/adaptive_overlay.dart';
import 'package:sinavist/shared/widgets/kadro_badge.dart';
import 'package:sinavist/shared/widgets/section_title.dart';
import 'package:sinavist/shared/widgets/tactile_card.dart';
import 'package:sinavist/shared/widgets/tugrul_avatar.dart';
import 'package:sinavist/shared/widgets/workshop_scope_bridge_banner.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

/// Harita ile Öğren & Dilsiz Harita Atölyesi Ana Ekranı
///
/// Angular/Web benzetmesi: Bu ekran, adayın dilsiz harita ve görsel coğrafya
/// modüllerini seçtiği `MapPracticeHubComponent` dashboard görünümüdür.
class MapPracticeHubScreen extends ConsumerWidget {
  const MapPracticeHubScreen({super.key});

  Future<void> _startPractice(
    BuildContext context,
    WidgetRef ref,
    MapPracticeCategory category, {
    MapInteractionType? customType,
  }) async {
    final repo = ref.read(mapPracticeRepositoryProvider);
    final selection = readOrWatchExamSelection(ref, watch: false);
    List<MapChallenge> challenges;

    if (category == MapPracticeCategory.provinces && customType != null) {
      challenges = await repo.getDynamicProvinceChallenges(
        count: 10,
        type: customType,
        selection: selection,
      );
    } else {
      challenges = await repo.getChallengesByCategory(
        category,
        count: 10,
        selection: selection,
      );
    }

    if (!context.mounted) return;

    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(
        builder: (_) => MapChallengeScreen(
          challenges: challenges,
          sessionTitle: category.title,
        ),
      ),
    );
  }

  void _showProvinceModeSheet(BuildContext context, WidgetRef ref) {
    AdaptiveOverlay.showModal<void>(
      context: context,
      title: 'Dilsiz Harita Antrenman Modu',
      subtitle: 'Nasıl pratik yapmak istersiniz?',
      dialogMaxWidth: 500,
      showMobileHeader: true,
      builder: (ctx) {
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _ModeTile(
                  icon: PhosphorIconsRegular.handPointing,
                  title: 'Haritada İle Dokun (Zor)',
                  subtitle: 'Ekranda ilin adı yazar, siz Türkiye haritasında o ile dokunursunuz.',
                  color: Theme.of(context).colorScheme.primary,
                  onTap: () {
                    Navigator.of(ctx).pop();
                    _startPractice(
                      context,
                      ref,
                      MapPracticeCategory.provinces,
                      customType: MapInteractionType.tapProvince,
                    );
                  },
                ),
                const SizedBox(height: 10),
                _ModeTile(
                  icon: PhosphorIconsRegular.target,
                  title: 'Parlayan İli Tanı (Çoktan Seçmeli)',
                  subtitle: 'Haritada rastgele bir il parlar, siz 4 seçenek arasından doğru ili seçersiniz.',
                  color: Theme.of(context).colorScheme.tertiary,
                  onTap: () {
                    Navigator.of(ctx).pop();
                    _startPractice(
                      context,
                      ref,
                      MapPracticeCategory.provinces,
                      customType: MapInteractionType.identifyHighlighted,
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isCompact = ResponsiveBreakpoints.isCompact(context);
    final gridSpacing = isCompact ? AppSpacing.xs : AppSpacing.sm;
    final selection = readOrWatchExamSelection(ref);
    final repo = ref.watch(mapPracticeRepositoryProvider);
    final showScopeBridge =
        !selection.isDefaultLisansGk &&
        !repo.hasDedicatedChallengesFor(selection);

    return Scaffold(
      appBar: AppBar(title: const Text('Harita Atölyesi')),
      body: ResponsiveContentWrapper(
        maxWidth: ResponsiveBreakpoints.isLargeTablet(context) ? 1160 : 720,
        padding: EdgeInsets.zero,
        child: Scrollbar(
          child: ListView(
            padding: AppSpacing.pagePadding(context),
            children: [
              TactileCard(
                backgroundColor: Color.alphaBlend(
                  colorScheme.secondaryContainer.withAlpha(110),
                  colorScheme.surface,
                ),
                borderColor: colorScheme.secondary,
                lipColor: colorScheme.secondary,
                padding: const EdgeInsets.all(16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    TugrulAvatar(
                      mood: TugrulMood.geography,
                      size: 62,
                      ringColor: colorScheme.secondary,
                      onTap: () => TugrulTipsSheet.show(
                        context,
                        mood: TugrulMood.geography,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Türkiye Coğrafya Atölyesi',
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            'Madenler, tarım ürünleri, sınır kapıları ve yer şekillerini harita üzerinden pekiştirin.',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: colorScheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              if (showScopeBridge)
                WorkshopScopeBridgeBanner(
                  examTitle: selection.displayTitle,
                  margin: const EdgeInsets.only(top: 12),
                ),

              AppSpacing.gapMd,

              // 2. Vitrin Kartı: Dilsiz Harita (81 İl Refleksi)
              const SectionTitle('Şehir & Konum Hafızası'),
              TactileCard(
                onTap: () => _showProvinceModeSheet(context, ref),
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: colorScheme.primaryContainer,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: PhosphorIcon(
                        PhosphorIconsDuotone.mapPin,
                        size: 26,
                        color: colorScheme.onPrimaryContainer,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                'Dilsiz Harita (81 İl)',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              KadroBadge(
                                label: 'Sonsuz Pratik',
                                backgroundColor: colorScheme.secondary
                                    .withValues(alpha: 0.15),
                                foregroundColor: colorScheme.secondary,
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Haritada rastgele parlayan illeri tanıyın veya istenen ili haritada dokunarak bulun.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              height: 1.35,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    PhosphorIcon(
                      PhosphorIconsRegular.caretRight,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ),

              AppSpacing.gapMd,

              // 3. Konu Bazlı Harita Havzaları (2x2 Grid)
              const SectionTitle('Tematik Harita Havzaları'),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: _CategoryCard(
                        title: 'Tarım & Hayvancılık',
                        subtitle:
                            'Lider iller, mikroklima ve yetiştirilmeyenler',
                        badgeText: 'Tarım',
                        icon: PhosphorIconsDuotone.plant,
                        color: Theme.of(context).colorScheme.secondary,
                        onTap: () => _startPractice(
                          context,
                          ref,
                          MapPracticeCategory.agriculture,
                        ),
                      ),
                    ),
                    SizedBox(width: gridSpacing),
                    Expanded(
                      child: _CategoryCard(
                        title: 'Madenler & Enerji',
                        subtitle: 'Bor, petrol, taş kömürü ve santraller',
                        badgeText: 'Madenler',
                        icon: PhosphorIconsDuotone.hammer,
                        color: Theme.of(context).colorScheme.primary,
                        onTap: () => _startPractice(
                          context,
                          ref,
                          MapPracticeCategory.mines,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(height: gridSpacing),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: _CategoryCard(
                        title: 'Plato, Dağ & Göller',
                        subtitle: 'Karstik göller, horst-graben ve platolar',
                        badgeText: 'Fiziki',
                        icon: PhosphorIconsDuotone.mountains,
                        color: Theme.of(context).colorScheme.tertiary,
                        onTap: () => _startPractice(
                          context,
                          ref,
                          MapPracticeCategory.physical,
                        ),
                      ),
                    ),
                    SizedBox(width: gridSpacing),
                    Expanded(
                      child: _CategoryCard(
                        title: 'Sanayi & Limanlar',
                        subtitle: 'Hinterlandı dar/geniş limanlar ve tesisler',
                        badgeText: 'Sanayi',
                        icon: PhosphorIconsDuotone.factory,
                        color: Theme.of(context).colorScheme.primary,
                        onTap: () => _startPractice(
                          context,
                          ref,
                          MapPracticeCategory.industry,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              AppSpacing.gapSm,

              // 4. Tarih Haritası (Kurtuluş Savaşı & Kongreler)
              TactileCard(
                onTap: () =>
                    _startPractice(context, ref, MapPracticeCategory.history),
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.error
                            .withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: PhosphorIcon(
                        PhosphorIconsRegular.scroll,
                        size: 24,
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                'Tarih: Millî Mücadele Haritası',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              KadroBadge(
                                label: 'Kurtuluş Savaşı',
                                backgroundColor: colorScheme.error.withValues(
                                  alpha: 0.12,
                                ),
                                foregroundColor: colorScheme.error,
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Doğu/Güney/Batı cepheleri, genelgeler, kongre rotası ve ilk kurşun.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    PhosphorIcon(
                      PhosphorIconsRegular.caretRight,
                      color: theme.colorScheme.onSurfaceVariant,
                      size: 18,
                    ),
                  ],
                ),
              ),

              AppSpacing.gapMd,

              // 5. Genel Harita Maratonu
              const SectionTitle('Sınav Düzeni'),
              TactileCard(
                onTap: () =>
                    _startPractice(context, ref, MapPracticeCategory.marathon),
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.tertiary
                            .withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: PhosphorIcon(
                        PhosphorIconsRegular.trophy,
                        size: 22,
                        color: Theme.of(context).colorScheme.tertiary,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Genel Harita Maratonu',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Tüm konulardan ve 81 ilden karma 10 soruluk hızlı görsel deneme.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    FilledButton(
                      onPressed: () => _startPractice(
                        context,
                        ref,
                        MapPracticeCategory.marathon,
                      ),
                      child: const Text('Başla'),
                    ),
                  ],
                ),
              ),

              AppSpacing.gapLg,
            ],
          ),
        ),
      ),
    );
  }
}

/// Harita antrenman modu seçim satırı (ikon + başlık + açıklama + ok).
///
/// Elle yazılmış `InkWell` + `Container(Border.all)` yerine ortak
/// [TactileCard] kullanır. Web/Angular Karşılığı: `<app-mode-option>`.
class _ModeTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final VoidCallback onTap;

  const _ModeTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return TactileCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      borderRadius: 14,
      backgroundColor: color.withValues(alpha: 0.08),
      borderColor: color.withValues(alpha: 0.25),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(12),
            ),
            child: PhosphorIcon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          PhosphorIcon(PhosphorIconsRegular.caretRight, size: 18, color: color),
        ],
      ),
    );
  }
}

/// Tematik harita havzası kartı (ikon + rozet + başlık + açıklama).
///
/// Web/Angular Karşılığı: `@Input()` alan `<app-map-category-card>` bileşeni.
class _CategoryCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final String badgeText;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _CategoryCard({
    required this.title,
    required this.subtitle,
    required this.badgeText,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return TactileCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: PhosphorIcon(icon, size: 20, color: color),
              ),
              const Spacer(),
              KadroBadge(
                label: badgeText,
                backgroundColor: color.withValues(alpha: 0.1),
                foregroundColor: color,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            title,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Expanded(
            child: Text(
              subtitle,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                height: 1.3,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
