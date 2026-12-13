import 'package:flutter/material.dart';
import 'package:sinavist/core/theme/app_spacing.dart';
import 'package:sinavist/core/utils/responsive_layout.dart';
import 'package:sinavist/features/lessons/presentation/widgets/topic_test_card_layout.dart';
import 'package:sinavist/shared/widgets/kadro_skeleton.dart';

/// Konu test listesinin (başlık kartı + Konu Anlatımı kartı + test kartları)
/// yükleme iskeleti.
///
/// Gerçek ekranla AYNI sarmalayıcı (`ResponsiveContentWrapper`), aynı dolgu ve
/// aynı kart iskeletini kullanır; satır yükseklikleri gerçek metin
/// stillerinden ([KadroSkeletonLine]) gelir. Böylece içerik yüklendiğinde
/// kartlar iskeletlerin tam üstüne oturur ve sayfa zıplamaz.
///
/// Gerçek ekranda kart yapısı değişirse bu dosya birlikte güncellenmelidir.
///
/// Angular/Web Karşılığı: Sayfanın şablonunu birebir taklit eden
/// `<app-topic-tests-skeleton>` bileşeni.
class TopicTestsSkeleton extends StatelessWidget {
  /// Üst sekmeye gömülü görünümde (avatar yok, 720 sınırı yok) mi?
  final bool isEmbedded;

  /// Ekranı doldurmak için çizilen test kartı sayısı (fazlası kırpılır).
  final int testCardCount;

  const TopicTestsSkeleton({
    super.key,
    this.isEmbedded = false,
    this.testCardCount = 8,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Semantics(
      label: 'Yükleniyor',
      excludeSemantics: true,
      child: ResponsiveContentWrapper(
        maxWidth: isEmbedded ? double.infinity : 720,
        padding: EdgeInsets.zero,
        child: ListView(
          physics: const NeverScrollableScrollPhysics(),
          padding: isEmbedded
              ? const EdgeInsets.all(20)
              : AppSpacing.pagePadding(context),
          children: [
            // Başlık kartı: avatar + "<Konu> Testleri" + kısa açıklama
            KadroSkeletonCard(
              backgroundColor: colorScheme.surfaceContainerLow,
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  if (!isEmbedded) ...[
                    const KadroSkeletonBox(
                      width: 52,
                      height: 52,
                      borderRadius: 26,
                    ),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        KadroSkeletonLine(
                          style: textTheme.titleMedium,
                          width: 200,
                        ),
                        const SizedBox(height: 2),
                        KadroSkeletonLine(
                          style: textTheme.bodySmall,
                          // Gerçek ekrandaki açıklamayla aynı metin: satır
                          // sayısı (kaç satıra bölündüğü) birebir eşleşir.
                          sampleText: isEmbedded
                              ? '0 Test · 0 Soru · Kolaydan zora'
                              : 'Kolaydan zora 10\'ar soruluk testler halinde hazırlanmıştır.',
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            AppSpacing.gapMd,
            // "Konu Anlatımı" giriş kartı
            Padding(
              padding: AppSpacing.cardMarginBottom,
              child: KadroSkeletonCard(
                child: Row(
                  children: [
                    const KadroSkeletonBox(
                      width: 24,
                      height: 24,
                      borderRadius: 6,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: KadroSkeletonLine(
                        style: textTheme.titleSmall,
                        width: 120,
                      ),
                    ),
                    const KadroSkeletonBox(
                      width: 18,
                      height: 18,
                      borderRadius: 6,
                    ),
                  ],
                ),
              ),
            ),
            for (var i = 0; i < testCardCount; i++)
              const Padding(
                padding: AppSpacing.cardMarginBottom,
                child: TopicTestCardSkeleton(),
              ),
          ],
        ),
      ),
    );
  }
}
