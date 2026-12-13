import 'package:sinavist/core/legal/legal_texts.g.dart';

/// Sınavist hukuki metinleri ve yasal bağlantılar.
///
/// Metinlerin kendisi `docs/legal/*.md` dosyalarından üretilen
/// [LegalTexts] sınıfındadır (`node tools/legal/build_legal_texts.mjs`);
/// web'deki `/gizlilik` ve `/kullanim-kosullari` sayfalarıyla aynı kaynaktan
/// gelir. Metni değiştirmek için Markdown kaynağını düzenleyip betiği çalıştırın.
class LegalDocuments {
  LegalDocuments._();

  /// Destek ve KVKK başvuru e-postası.
  static const String contactEmail = 'destek@sinavist.com.tr';

  /// Mağazalara girilen gizlilik politikası adresi.
  static const String privacyPolicyUrl = 'https://sinavist.com.tr/gizlilik';

  /// Kullanım koşulları adresi.
  static const String termsUrl = 'https://sinavist.com.tr/kullanim-kosullari';

  /// Google Play "hesap silme" kuralı için uygulama dışı silme adresi.
  static const String accountDeletionUrl = 'https://sinavist.com.tr/hesap-silme';

  /// Metinlerin son güncellenme tarihi.
  static const String lastUpdated = LegalTexts.lastUpdated;

  /// ÖSYM ve resmî kurumlardan bağımsızlık kısa bildirimi.
  static const String shortOsymDisclaimer =
      'Sınavist bağımsız bir KPSS hazırlık hizmetidir; ÖSYM, MEB veya başka bir '
      'resmî kurumla bağlantısı yoktur. Sorular ÖSYM\'nin çıkmış soruları '
      'değil, sınav formatına uygun hazırlanmış özgün sorulardır.';

  /// Gizlilik Politikası ve KVKK Aydınlatma Metni.
  static const String privacyTitle = LegalTexts.privacyTitle;
  static const String privacyBody = LegalTexts.privacyBody;

  /// Kullanım Koşulları.
  static const String termsTitle = LegalTexts.termsTitle;
  static const String termsBody = LegalTexts.termsBody;
}
