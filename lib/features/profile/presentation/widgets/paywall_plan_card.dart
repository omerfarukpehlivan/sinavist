import 'package:flutter/material.dart';
import 'package:sinavist/shared/widgets/kadro_badge.dart';
import 'package:sinavist/shared/widgets/tactile_card.dart';
import 'package:sinavist/shared/widgets/tugrul_avatar.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

/// Paywall'daki abonelik planı kartı: tam genişlikte YATAY, kapak solda
/// (marka gradyanı + Tuğrul + plan adı + fiyat), içerik sağda.
///
/// Web'deki dikey plan kartının (üstte kapak, altta içerik) mobil karşılığıdır;
/// üst/alt ayrım burada sol/sağ ayrıma dönüşür ve kesim eğik çizilir. Üç kartın
/// da yüksekliği [cardHeight] ile sabittir (içerik uzunluğundan bağımsız).
///
/// Angular/Web Karşılığı: `grid-template-columns: 42% 1fr` ile iki bölmeli,
/// `clip-path: polygon(...)` ile eğik kesimli `<app-plan-card>`.
class PaywallPlanCard extends StatelessWidget {
  /// 1.0 yazı ölçeğinde kart yüksekliği; büyük yazıda orantılı büyür.
  static const double cardHeight = 136;

  final String title;
  final String priceText;
  final String subText;
  final String? badge;
  final bool isSelected;
  final bool isRecommended;
  final VoidCallback onTap;

  const PaywallPlanCard({
    super.key,
    required this.title,
    required this.priceText,
    required this.subText,
    required this.isSelected,
    required this.isRecommended,
    required this.onTap,
    this.badge,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final height = MediaQuery.textScalerOf(context).scale(cardHeight);

    final coverStart = isRecommended
        ? colorScheme.primary
        : colorScheme.inverseSurface;
    final coverEnd = isRecommended
        ? Color.alphaBlend(
            colorScheme.tertiary.withAlpha(90),
            colorScheme.primary,
          )
        : Color.alphaBlend(
            colorScheme.primary.withAlpha(110),
            colorScheme.inverseSurface,
          );
    final onCover = isRecommended
        ? colorScheme.onPrimary
        : colorScheme.onInverseSurface;

    return Semantics(
      button: true,
      selected: isSelected,
      label: '$title, $priceText',
      child: SizedBox(
        height: height,
        child: TactileCard(
          onTap: onTap,
          padding: EdgeInsets.zero,
          backgroundColor: isSelected
              ? Color.alphaBlend(
                  colorScheme.primaryContainer.withAlpha(90),
                  colorScheme.surface,
                )
              : colorScheme.surface,
          borderColor: isSelected
              ? colorScheme.primary
              : colorScheme.outlineVariant,
          lipColor: isSelected ? colorScheme.primary : null,
          child: Row(
            children: [
              Expanded(
                flex: 5,
                child: ClipPath(
                  clipper: const _SlantedRightEdgeClipper(slant: 14),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [coverStart, coverEnd],
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 10, 20, 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Row(
                            children: [
                              TugrulAvatar(
                                mood: isRecommended
                                    ? TugrulMood.pro
                                    : TugrulMood.coach,
                                size: 30,
                                ringColor: onCover.withAlpha(110),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  'SINAVİST PRO',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: onCover.withAlpha(200),
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.6,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              color: onCover,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              priceText,
                              maxLines: 1,
                              style: theme.textTheme.titleLarge?.copyWith(
                                color: onCover,
                                fontWeight: FontWeight.w800,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                flex: 6,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(4, 12, 12, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: badge == null
                                ? const SizedBox.shrink()
                                : Align(
                                    alignment: Alignment.centerLeft,
                                    child: KadroBadge(
                                      label: badge!,
                                      tone: KadroBadgeTone.tertiary,
                                    ),
                                  ),
                          ),
                          PhosphorIcon(
                            isSelected
                                ? PhosphorIconsFill.checkCircle
                                : PhosphorIconsRegular.circle,
                            color: isSelected
                                ? colorScheme.primary
                                : colorScheme.outline,
                            size: 22,
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        subText,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        'Sınırsız soru · Tüm denemeler · Reklamsız',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colorScheme.onSurface,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Sağ kenarı eğik kesen kırpıcı (web'deki eğik kapak geçişinin karşılığı).
class _SlantedRightEdgeClipper extends CustomClipper<Path> {
  final double slant;

  const _SlantedRightEdgeClipper({required this.slant});

  @override
  Path getClip(Size size) {
    return Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width - slant, size.height)
      ..lineTo(0, size.height)
      ..close();
  }

  @override
  bool shouldReclip(covariant _SlantedRightEdgeClipper oldClipper) =>
      oldClipper.slant != slant;
}
