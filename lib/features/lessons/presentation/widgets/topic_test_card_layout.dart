import 'package:flutter/material.dart';
import 'package:sinavist/shared/widgets/kadro_skeleton.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

/// Konu test kartının SABİT yükseklikli iç düzeni.
///
/// Üst satır: solda [badges] (tek satır, taşarsa kısalır), sağda [actions].
/// Alt satır: [statusLine] (ör. "Çözüldü · 7D 3Y" ya da "Henüz çözülmedi").
/// Her iki satır da her zaman çizildiği için kart yüksekliği içerikten
/// bağımsızdır; yükleme iskeleti ([TopicTestCardSkeleton]) aynı düzeni
/// kullandığından içerik geldiğinde sayfa zıplamaz.
///
/// Angular/Web Karşılığı: İçeriğe göre değişmeyen `grid-template-rows: auto auto`
/// kart şablonu.
class TopicTestCardLayout extends StatelessWidget {
  final Widget badges;
  final Widget actions;
  final Widget statusLine;

  const TopicTestCardLayout({
    super.key,
    required this.badges,
    required this.actions,
    required this.statusLine,
  });

  @override
  Widget build(BuildContext context) {
    // Büyük yazı ölçeğinde eylemler rozetlerin altına iner (taşmayı önler).
    final largeText = MediaQuery.textScalerOf(context).scale(10) > 13;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (largeText) ...[
          badges,
          Align(alignment: Alignment.centerRight, child: actions),
        ] else
          Row(
            children: [
              Expanded(child: badges),
              actions,
            ],
          ),
        const SizedBox(height: 6),
        statusLine,
      ],
    );
  }
}

/// Test kartının sağındaki eylemler: PDF indir + "Test Çöz / Tekrar Çöz".
/// Gerçek kart ve iskelet aynı ölçüleri kullansın diye tek yerde tanımlıdır.
class TopicTestCardActions extends StatelessWidget {
  final String startLabel;
  final VoidCallback? onPdf;
  final VoidCallback? onStart;
  final Key? pdfKey;

  const TopicTestCardActions({
    super.key,
    required this.startLabel,
    this.onPdf,
    this.onStart,
    this.pdfKey,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(width: 8),
        IconButton(
          key: pdfKey,
          tooltip: 'PDF İndir',
          onPressed: onPdf,
          visualDensity: VisualDensity.compact,
          constraints: const BoxConstraints(minWidth: 38, minHeight: 38),
          icon: PhosphorIcon(
            PhosphorIconsRegular.filePdf,
            size: 20,
            color: colorScheme.primary,
          ),
        ),
        const SizedBox(width: 4),
        FilledButton.tonal(
          onPressed: onStart,
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 38),
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          ),
          child: Text(startLabel),
        ),
      ],
    );
  }
}

/// [TopicTestCardLayout]'un yükleme iskeleti. Eylemler görünmez ama gerçek
/// ölçülerle yer kaplar; rozet ve durum satırları gri kutudur.
class TopicTestCardSkeleton extends StatelessWidget {
  const TopicTestCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return KadroSkeletonCard(
      child: TopicTestCardLayout(
        badges: const Row(
          children: [
            KadroSkeletonBox(width: 64, height: 22, borderRadius: 10),
            SizedBox(width: 8),
            Flexible(
              // En çok 96 px; dar ekranda kalan alana sığacak şekilde kısalır.
              child: SizedBox(
                width: 96,
                child: KadroSkeletonBox(height: 22, borderRadius: 10),
              ),
            ),
          ],
        ),
        actions: ExcludeSemantics(
          child: Opacity(
            opacity: 0,
            child: IgnorePointer(
              child: TopicTestCardActions(startLabel: 'Test Çöz'),
            ),
          ),
        ),
        statusLine: const Align(
          alignment: Alignment.centerLeft,
          child: KadroSkeletonBox(width: 120, height: 22, borderRadius: 10),
        ),
      ),
    );
  }
}
