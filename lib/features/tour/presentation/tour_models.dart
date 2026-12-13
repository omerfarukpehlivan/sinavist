import 'package:flutter/foundation.dart';
import 'package:sinavist/shared/widgets/tugrul_avatar.dart';

/// Turun tek adımı: vurgulanan öğe ve Tuğrul'un konuşma balonu.
@immutable
class TourStep {
  /// Vurgulanacak [TourAnchor] kimliği; `null` ise balon ekranın ortasında çıkar.
  final String? anchorId;
  final String title;
  final String body;
  final TugrulMood mood;

  /// Vurgu deliğinin öğe çevresindeki boşluğu.
  final double padding;

  /// Yuvarlak vurgu (avatar gibi öğeler için).
  final bool circular;

  const TourStep({
    this.anchorId,
    required this.title,
    required this.body,
    this.mood = TugrulMood.coach,
    this.padding = 6,
    this.circular = false,
  });
}

/// Bir turun adımları ve son adımdaki eylem düğmeleri.
@immutable
class TourDefinition {
  final String id;
  final List<TourStep> steps;

  /// Son adımda birincil düğme etiketi (örn. "İlk Testimi Çöz").
  /// `null` ise "Anladım" gösterilir.
  final String? ctaLabel;

  /// [ctaLabel] varken ikincil düğme etiketi.
  final String secondaryLabel;

  const TourDefinition({
    required this.id,
    required this.steps,
    this.ctaLabel,
    this.secondaryLabel = 'Daha Sonra',
  });
}

/// Turun nasıl kapandığı.
enum TourOutcome {
  /// Son adıma kadar ilerlendi.
  completed,

  /// "Atla" veya geri tuşu ile kapatıldı.
  skipped,

  /// Son adımdaki birincil eylem ([TourDefinition.ctaLabel]) seçildi.
  ctaPressed,
}
