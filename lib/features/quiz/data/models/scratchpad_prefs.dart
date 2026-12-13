import 'dart:convert';

import 'package:sinavist/features/quiz/data/scratchpad_rules.dart';

/// Karalama kâğıdının cihaz bazlı yerel kullanıcı tercihleri (§3.4).
///
/// Web/Angular Karşılığı: `ScratchpadPrefs` arayüzü ve `parseScratchpadPrefs`.
class ScratchpadPrefs {
  const ScratchpadPrefs({
    this.penWidth = ScratchPenWidth.medium,
    this.penInk = ScratchInk.ink,
    this.eraserMode = ScratchEraserMode.partial,
    this.eraserSize = ScratchEraserSize.small,
    this.background = ScratchBackground.grid,
    this.stylusOnly = false,
    this.stylusPromptShown = false,
    this.autoOpen = false,
    this.introSeen = false,
  });

  static const ScratchpadPrefs defaults = ScratchpadPrefs();

  final ScratchPenWidth penWidth;
  final ScratchInk penInk;
  final ScratchEraserMode eraserMode;
  final ScratchEraserSize eraserSize;
  final ScratchBackground background;
  final bool stylusOnly;
  final bool stylusPromptShown;
  final bool autoOpen;
  final bool introSeen;

  /// Belirtilen alanları değiştirerek yeni bir [ScratchpadPrefs] örneği döner.
  ScratchpadPrefs copyWith({
    ScratchPenWidth? penWidth,
    ScratchInk? penInk,
    ScratchEraserMode? eraserMode,
    ScratchEraserSize? eraserSize,
    ScratchBackground? background,
    bool? stylusOnly,
    bool? stylusPromptShown,
    bool? autoOpen,
    bool? introSeen,
  }) => ScratchpadPrefs(
    penWidth: penWidth ?? this.penWidth,
    penInk: penInk ?? this.penInk,
    eraserMode: eraserMode ?? this.eraserMode,
    eraserSize: eraserSize ?? this.eraserSize,
    background: background ?? this.background,
    stylusOnly: stylusOnly ?? this.stylusOnly,
    stylusPromptShown: stylusPromptShown ?? this.stylusPromptShown,
    autoOpen: autoOpen ?? this.autoOpen,
    introSeen: introSeen ?? this.introSeen,
  );

  /// Ortak JSON sözleşmesine (`v: 1`) uygun harita üretir.
  Map<String, Object> toJson() => {
    'v': 1,
    'penWidth': penWidth.name,
    'penInk': penInk.name,
    'eraserMode': eraserMode.name,
    'eraserSize': eraserSize.name,
    'background': background.name,
    'stylusOnly': stylusOnly,
    'stylusPromptShown': stylusPromptShown,
    'autoOpen': autoOpen,
    'introSeen': introSeen,
  };

  /// JSON metnine dönüştürür.
  String toJsonString() => jsonEncode(toJson());

  /// §3.4 ayrıştırma kuralları. Asla hata fırlatmaz.
  static ScratchpadPrefs parse(String? raw) {
    if (raw == null || raw.trim().isEmpty) return defaults;
    Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      return defaults;
    }
    if (decoded is! Map<String, dynamic> || decoded['v'] != 1) return defaults;
    T pick<T extends Enum>(List<T> values, Object? v, T fallback) =>
        values.firstWhere((e) => e.name == v, orElse: () => fallback);
    bool flag(Object? v) => v is bool && v;
    return ScratchpadPrefs(
      penWidth: pick(
        ScratchPenWidth.values,
        decoded['penWidth'],
        ScratchPenWidth.medium,
      ),
      penInk: pick(ScratchInk.values, decoded['penInk'], ScratchInk.ink),
      eraserMode: pick(
        ScratchEraserMode.values,
        decoded['eraserMode'],
        ScratchEraserMode.partial,
      ),
      eraserSize: pick(
        ScratchEraserSize.values,
        decoded['eraserSize'],
        ScratchEraserSize.small,
      ),
      background: pick(
        ScratchBackground.values,
        decoded['background'],
        ScratchBackground.grid,
      ),
      stylusOnly: flag(decoded['stylusOnly']),
      stylusPromptShown: flag(decoded['stylusPromptShown']),
      autoOpen: flag(decoded['autoOpen']),
      introSeen: flag(decoded['introSeen']),
    );
  }
}
