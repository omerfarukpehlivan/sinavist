import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:sinavist/core/utils/figure_svg.dart';
import 'package:sinavist/core/utils/math_text.dart';
import 'package:sinavist/features/quiz/data/models/question.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Tek seferde A4 PDF'e dönüştürülebilecek azami soru sayısı (`TASK-161` ortak sözleşme).
const int kMaxPdfQuestions = 120;

/// PRO kullanıcılar için günlük azami A4 PDF üretim kotası (`TASK-161` ortak sözleşme).
const int kDailyPdfExportLimit = 10;

/// Şık harfleri (en fazla 5 şıklı KPSS formatı).
const List<String> kPdfOptionLetters = ['A', 'B', 'C', 'D', 'E'];

/// A4 Test PDF çıktı ayarlarını taşıyan değişmez (immutable) yapılandırma modeli.
///
/// Web/Angular karşılığı: `TestPdfOptions` TypeScript arayüzü (`src/domain/test-pdf.ts`).
@immutable
class TestPdfOptions {
  final String title;
  final String examScopeLabel;
  final bool includeAnswerKey;
  final bool includeSolutionsAndTraps;
  final bool includeOpticalSheet;
  final bool twoColumnLayout;
  final String? dateLabel;

  const TestPdfOptions({
    required this.title,
    required this.examScopeLabel,
    this.includeAnswerKey = true,
    this.includeSolutionsAndTraps = false,
    this.includeOpticalSheet = true,
    this.twoColumnLayout = true,
    this.dateLabel,
  });

  TestPdfOptions copyWith({
    String? title,
    String? examScopeLabel,
    bool? includeAnswerKey,
    bool? includeSolutionsAndTraps,
    bool? includeOpticalSheet,
    bool? twoColumnLayout,
    String? dateLabel,
  }) {
    return TestPdfOptions(
      title: title ?? this.title,
      examScopeLabel: examScopeLabel ?? this.examScopeLabel,
      includeAnswerKey: includeAnswerKey ?? this.includeAnswerKey,
      includeSolutionsAndTraps:
          includeSolutionsAndTraps ?? this.includeSolutionsAndTraps,
      includeOpticalSheet: includeOpticalSheet ?? this.includeOpticalSheet,
      twoColumnLayout: twoColumnLayout ?? this.twoColumnLayout,
      dateLabel: dateLabel ?? this.dateLabel,
    );
  }
}

/// Üretilen PDF belgesinin bayt çıktısı ve üst verileri.
@immutable
class GeneratedTestPdf {
  final Uint8List bytes;
  final int pageCount;
  final int questionCount;
  final int truncatedCount;
  final String fileName;

  const GeneratedTestPdf({
    required this.bytes,
    required this.pageCount,
    required this.questionCount,
    required this.truncatedCount,
    required this.fileName,
  });
}

/// PRO kullanıcıların günlük 10 PDF adil kullanım kotasını yerel
/// `SharedPreferences` üzerinde takip eden ve gün dönümünde sıfırlayan servis.
///
/// Web/Angular karşılığı: `localStorage` tabanlı günlük kota yöneticisi (`Signals`/Service).
class TestPdfQuotaService {
  TestPdfQuotaService._();

  static const String _dateKey = 'sinavist_pdf_export_quota_date';
  static const String _countKey = 'sinavist_pdf_export_quota_count';
  static const int dailyLimit = kDailyPdfExportLimit;

  static String _dayKey(DateTime dt) {
    final local = dt.toLocal();
    final y = local.year.toString().padLeft(4, '0');
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  /// Bugün kullanılmış PDF ihracı sayısını döner (gün değişmişse 0).
  static Future<int> getUsedToday({
    SharedPreferences? prefsOverride,
    DateTime? now,
  }) async {
    final prefs = prefsOverride ?? await SharedPreferences.getInstance();
    final today = _dayKey(now ?? DateTime.now());
    final savedDay = prefs.getString(_dateKey);
    if (savedDay != today) {
      return 0;
    }
    return math.max(0, prefs.getInt(_countKey) ?? 0);
  }

  /// Bugün kalan PDF üretim hakkını döner (`0..10`).
  static Future<int> getRemainingToday({
    SharedPreferences? prefsOverride,
    DateTime? now,
  }) async {
    final used = await getUsedToday(prefsOverride: prefsOverride, now: now);
    return math.max(0, dailyLimit - used);
  }

  /// Günlük kota dolmadıysa `true` döner.
  static Future<bool> canExportToday({
    SharedPreferences? prefsOverride,
    DateTime? now,
  }) async {
    final remaining = await getRemainingToday(
      prefsOverride: prefsOverride,
      now: now,
    );
    return remaining > 0;
  }

  /// Başarılı PDF üretiminden sonra günlük sayacı 1 artırır ve kalan hakkı döner.
  static Future<int> consumeOne({
    SharedPreferences? prefsOverride,
    DateTime? now,
  }) async {
    final prefs = prefsOverride ?? await SharedPreferences.getInstance();
    final today = _dayKey(now ?? DateTime.now());
    final currentUsed = await getUsedToday(prefsOverride: prefs, now: now);
    final nextUsed = (currentUsed + 1).clamp(0, dailyLimit);
    await prefs.setString(_dateKey, today);
    await prefs.setInt(_countKey, nextUsed);
    return math.max(0, dailyLimit - nextUsed);
  }
}

const Map<String, String> _superscriptMap = {
  '0': '⁰',
  '1': '¹',
  '2': '²',
  '3': '³',
  '4': '⁴',
  '5': '⁵',
  '6': '⁶',
  '7': '⁷',
  '8': '⁸',
  '9': '⁹',
  '+': '⁺',
  '-': '⁻',
  '(': '⁽',
  ')': '⁾',
  'n': 'ⁿ',
};

const Map<String, String> _subscriptMap = {
  '0': '₀',
  '1': '₁',
  '2': '₂',
  '3': '₃',
  '4': '₄',
  '5': '₅',
  '6': '₆',
  '7': '₇',
  '8': '₈',
  '9': '₉',
  '+': '₊',
  '-': '₋',
};

String _toMappedScript(
  String content,
  Map<String, String> map,
  String fallbackPrefix,
) {
  final trimmed = content.trim();
  if (trimmed.isEmpty) return '';
  final buf = StringBuffer();
  for (final rune in trimmed.runes) {
    final ch = String.fromCharCode(rune);
    final mapped = map[ch];
    if (mapped == null) {
      return trimmed.length == 1
          ? '$fallbackPrefix$trimmed'
          : '$fallbackPrefix($trimmed)';
    }
    buf.write(mapped);
  }
  return buf.toString();
}

({String content, int endIndex})? _readBalancedBraces(String str, int openIdx) {
  if (openIdx >= str.length || str[openIdx] != '{') return null;
  var depth = 0;
  for (var i = openIdx; i < str.length; i++) {
    if (str[i] == '{') {
      depth++;
    } else if (str[i] == '}') {
      depth--;
      if (depth == 0) {
        return (content: str.substring(openIdx + 1, i), endIndex: i + 1);
      }
    }
  }
  return null;
}

String _replaceLatexCommandWithOneArg(
  String input,
  String command,
  String Function(String arg) replacer,
) {
  var result = input;
  final token = '\\$command';
  var safety = 0;

  while (result.contains(token) && safety < 24) {
    safety++;
    final idx = result.indexOf(token);
    var pos = idx + token.length;
    while (pos < result.length && result[pos] == ' ') {
      pos++;
    }
    if (pos >= result.length || result[pos] != '{') break;

    final arg = _readBalancedBraces(result, pos);
    if (arg == null) break;

    result =
        result.substring(0, idx) +
        replacer(arg.content) +
        result.substring(arg.endIndex);
  }

  return result;
}

String _replaceLatexCommandWithTwoArgs(
  String input,
  String command,
  String Function(String a, String b) replacer,
) {
  var result = input;
  final token = '\\$command';
  var safety = 0;

  while (result.contains(token) && safety < 24) {
    safety++;
    final idx = result.indexOf(token);
    var pos = idx + token.length;
    while (pos < result.length && result[pos] == ' ') {
      pos++;
    }
    if (pos >= result.length || result[pos] != '{') break;

    final first = _readBalancedBraces(result, pos);
    if (first == null) break;
    pos = first.endIndex;
    while (pos < result.length && result[pos] == ' ') {
      pos++;
    }
    if (pos >= result.length || result[pos] != '{') break;

    final second = _readBalancedBraces(result, pos);
    if (second == null) break;

    result =
        result.substring(0, idx) +
        replacer(first.content, second.content) +
        result.substring(second.endIndex);
  }

  return result;
}

String _formatSimpleFraction(String num, String den) {
  final n = num.trim();
  final d = den.trim();
  final simpleN = RegExp(r'^[a-zA-Z0-9]+$').hasMatch(n);
  final simpleD = RegExp(r'^[a-zA-Z0-9]+$').hasMatch(d);
  return '${simpleN ? n : '($n)'}/${simpleD ? d : '($d)'}';
}

String _latexToReadableUnicode(String expr) {
  var s = expr.trim();

  s = _replaceLatexCommandWithOneArg(s, 'text', (a) => a);
  s = _replaceLatexCommandWithOneArg(s, 'mathrm', (a) => a);
  s = _replaceLatexCommandWithOneArg(s, 'mathbf', (a) => a);
  s = _replaceLatexCommandWithOneArg(s, 'overline', (a) => a);

  s = _replaceLatexCommandWithTwoArgs(s, 'frac', _formatSimpleFraction);
  s = _replaceLatexCommandWithTwoArgs(s, 'dfrac', _formatSimpleFraction);
  s = _replaceLatexCommandWithTwoArgs(s, 'tfrac', _formatSimpleFraction);

  s = s.replaceAllMapped(
    RegExp(r'\\sqrt\s*\[([^\]]+)\]\s*\{([^{}]+)\}'),
    (m) =>
        '${_toMappedScript(m.group(1)!, _superscriptMap, '^')}√(${m.group(2)!.trim()})',
  );
  s = _replaceLatexCommandWithOneArg(s, 'sqrt', (a) {
    final t = a.trim();
    return RegExp(r'^[a-zA-Z0-9]+$').hasMatch(t) ? '√$t' : '√($t)';
  });

  s = s
      .replaceAll(RegExp(r'\^\s*\\circ'), '°')
      .replaceAll(RegExp(r'\^\s*\{\s*\\circ\s*\}'), '°')
      .replaceAll(RegExp(r'\\left\b|\\right\b'), '')
      .replaceAll(RegExp(r'\\times\b'), '×')
      .replaceAll(RegExp(r'\\cdot\b'), '·')
      .replaceAll(RegExp(r'\\div\b'), '÷')
      .replaceAll(RegExp(r'\\pm\b'), '±')
      .replaceAll(RegExp(r'\\mp\b'), '∓')
      .replaceAll(RegExp(r'\\leq\b|\\le\b'), '≤')
      .replaceAll(RegExp(r'\\geq\b|\\ge\b'), '≥')
      .replaceAll(RegExp(r'\\neq\b|\\ne\b'), '≠')
      .replaceAll(RegExp(r'\\approx\b'), '≈')
      .replaceAll(RegExp(r'\\equiv\b'), '≡')
      .replaceAll(RegExp(r'\\infty\b'), '∞')
      .replaceAll(RegExp(r'\\pi\b'), 'π')
      .replaceAll(RegExp(r'\\alpha\b'), 'α')
      .replaceAll(RegExp(r'\\beta\b'), 'β')
      .replaceAll(RegExp(r'\\gamma\b'), 'γ')
      .replaceAll(RegExp(r'\\theta\b'), 'θ')
      .replaceAll(RegExp(r'\\Delta\b'), 'Δ')
      .replaceAll(RegExp(r'\\angle\b'), '∠')
      .replaceAll(RegExp(r'\\perp\b'), '⊥')
      .replaceAll(RegExp(r'\\parallel\b'), '∥')
      .replaceAll(RegExp(r'\\notin\b'), '∉')
      .replaceAll(RegExp(r'\\in\b'), '∈')
      .replaceAll(RegExp(r'\\subseteq\b'), '⊆')
      .replaceAll(RegExp(r'\\subset\b'), '⊂')
      .replaceAll(RegExp(r'\\cup\b'), '∪')
      .replaceAll(RegExp(r'\\cap\b'), '∩')
      .replaceAll(RegExp(r'\\emptyset\b|\\varnothing\b'), '∅')
      .replaceAll(RegExp(r'\\Rightarrow\b'), '⇒')
      .replaceAll(RegExp(r'\\rightarrow\b|\\to\b'), '→')
      .replaceAll(RegExp(r'\\Leftarrow\b'), '⇐')
      .replaceAll(RegExp(r'\\leftarrow\b'), '←')
      .replaceAll(RegExp(r'\\Leftrightarrow\b'), '⇔')
      .replaceAll(RegExp(r'\\ldots\b|\\cdots\b|\\dots\b'), '…')
      .replaceAll(r'\,', ' ')
      .replaceAll(r'\;', ' ')
      .replaceAll(RegExp(r'\\quad\b'), '  ')
      .replaceAll(r'\%', '%')
      .replaceAll(r'\{', '{')
      .replaceAll(r'\}', '}');

  s = s.replaceAllMapped(
    RegExp(r'\^\{([^{}]+)\}'),
    (m) => _toMappedScript(m.group(1)!, _superscriptMap, '^'),
  );
  s = s.replaceAllMapped(
    RegExp(r'\^([0-9n+-])'),
    (m) => _toMappedScript(m.group(1)!, _superscriptMap, '^'),
  );
  s = s.replaceAllMapped(
    RegExp(r'_\{([^{}]+)\}'),
    (m) => _toMappedScript(m.group(1)!, _subscriptMap, '_'),
  );
  s = s.replaceAllMapped(
    RegExp(r'_([0-9])'),
    (m) => _toMappedScript(m.group(1)!, _subscriptMap, '_'),
  );

  return s
      .replaceAll(RegExp(r'[{}]'), '')
      .replaceAll(RegExp(r'\s{2,}'), ' ')
      .trim();
}

/// Soru, şık veya açıklama metnindeki Türkçe karakterleri koruyarak `$...$` /
/// `$$...$$` LaTeX matematik ifadelerini DejaVuSans PDF fontunda okunaklı
/// Unicode karşılıklarına dönüştürür ve yazdırılamayan emojileri temizler.
String formatMathTextForPdf(String? raw) {
  if (raw == null || raw.isEmpty) return '';
  final normalized = raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  final segments = parseMathSegments(normalized);
  final rendered = segments
      .map((seg) => seg.isMath ? _latexToReadableUnicode(seg.value) : seg.value)
      .join();

  // Kontrol karakterleri, varyasyon seçiciler ve BMP dışı emojileri temizle.
  final buf = StringBuffer();
  for (final rune in rendered.runes) {
    if (rune <= 0x08 ||
        rune == 0x0B ||
        rune == 0x0C ||
        (rune >= 0x0E && rune <= 0x1F) ||
        rune == 0x7F ||
        rune == 0xFE0F ||
        rune == 0x200D ||
        (rune >= 0x1F000 && rune <= 0x1FAFF) ||
        (rune >= 0x2600 && rune <= 0x27BF)) {
      continue;
    }
    buf.writeCharCode(rune);
  }

  return buf.toString().replaceAll(RegExp(r'[ \t]{2,}'), ' ').trim();
}

/// Türkçe karakter ve matematik gliflerini destekleyen gömülü TTF fontlarıyla
/// yazdırılabilir A4 Test Kitapçığı + Kodlamalı Optik Form + Cevap Anahtarı +
/// Çözüm & ÖSYM Çeldirici Tuzağı PDF belgesi üreten servis (`TASK-161`).
///
/// Web/Angular karşılığı: `src/lib/pdf/test-pdf-export-service.ts` (`pdf-lib`).
class TestPdfExportService {
  TestPdfExportService._();

  static const int maxQuestions = kMaxPdfQuestions;
  static const int dailyLimit = kDailyPdfExportLimit;

  // Sınavist Baskı Renk Paleti
  static const PdfColor _colorCobalt = PdfColor.fromInt(0xFF2140D4);
  static const PdfColor _colorInk = PdfColor.fromInt(0xFF0F172A);
  static const PdfColor _colorMuted = PdfColor.fromInt(0xFF475569);
  static const PdfColor _colorRule = PdfColor.fromInt(0xFFD1D9E6);
  static const PdfColor _colorSurface = PdfColor.fromInt(0xFFF6F8FC);
  static const PdfColor _colorZebra = PdfColor.fromInt(0xFFFBFCFE);
  static const PdfColor _colorEmerald = PdfColor.fromInt(0xFF047857);
  static const PdfColor _colorEmeraldBg = PdfColor.fromInt(0xFFECFDF5);
  static const PdfColor _colorAmber = PdfColor.fromInt(0xFFB45309);
  static const PdfColor _colorAmberBg = PdfColor.fromInt(0xFFFFFBEB);
  static const PdfColor _colorAmberBorder = PdfColor.fromInt(0xFFF5D685);

  static const double _marginX = 36;
  static const double _marginTop = 36;
  static const double _marginBottom = 42;
  static const double _columnGutter = 20;

  static Future<({pw.Font regular, pw.Font bold})>? _cachedFontsFuture;

  static Future<({pw.Font regular, pw.Font bold})> _loadBundledFonts() {
    return _cachedFontsFuture ??= () async {
      final regularData = await rootBundle.load('assets/fonts/DejaVuSans.ttf');
      final boldData = await rootBundle.load(
        'assets/fonts/DejaVuSans-Bold.ttf',
      );
      return (regular: pw.Font.ttf(regularData), bold: pw.Font.ttf(boldData));
    }();
  }

  /// Soru listesini ortak `120` soru tavanına kırpar ve kırpılan adedi döner.
  static ({List<Question> items, int truncatedCount}) clampQuestions(
    List<Question> questions,
  ) {
    if (questions.length <= maxQuestions) {
      return (items: List<Question>.from(questions), truncatedCount: 0);
    }
    return (
      items: questions.sublist(0, maxQuestions),
      truncatedCount: questions.length - maxQuestions,
    );
  }

  /// Başlıktan Türkçe karakterlerden arındırılmış güvenli PDF dosya adı üretir.
  static String buildFileName(String title) {
    final ascii = title
        .toLowerCase()
        .replaceAll('ğ', 'g')
        .replaceAll('ü', 'u')
        .replaceAll('ş', 's')
        .replaceAll('ı', 'i')
        .replaceAll('i̇', 'i')
        .replaceAll('ö', 'o')
        .replaceAll('ç', 'c')
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    final clipped = ascii.length > 64 ? ascii.substring(0, 64) : ascii;
    return 'sinavist-${clipped.isEmpty ? 'test' : clipped}-a4.pdf';
  }

  /// Tarih etiketini `GG.AA.YYYY` biçiminde üretir.
  static String formatDateTr([DateTime? date]) {
    final d = (date ?? DateTime.now()).toLocal();
    final day = d.day.toString().padLeft(2, '0');
    final month = d.month.toString().padLeft(2, '0');
    return '$day.$month.${d.year}';
  }

  /// Verilen sorulardan ve seçeneklerden A4 PDF belgesini (`Uint8List`) üretir.
  static Future<GeneratedTestPdf> generate({
    required List<Question> questions,
    required TestPdfOptions options,
  }) async {
    final clamped = clampQuestions(questions);
    final items = clamped.items;
    if (items.isEmpty) {
      throw ArgumentError('PDF oluşturmak için en az 1 soru gereklidir.');
    }

    final fonts = await _loadBundledFonts();
    final dateLabel = options.dateLabel ?? formatDateTr();
    final pdfTheme = pw.ThemeData.withFont(
      base: fonts.regular,
      bold: fonts.bold,
      italic: fonts.regular,
      boldItalic: fonts.bold,
    );

    final doc = pw.Document(
      theme: pdfTheme,
      title: '${formatMathTextForPdf(options.title)} — Sınavist',
      author: 'Sınavist',
      subject: formatMathTextForPdf(options.examScopeLabel),
      creator: 'Sınavist A4 Test PDF Oluşturucu',
    );

    final contentWidth = PdfPageFormat.a4.width - _marginX * 2;
    final colWidth = options.twoColumnLayout
        ? (contentWidth - _columnGutter) / 2
        : contentWidth;

    final bodyChildren = <pw.Widget>[];

    // 1. Bölüm: Soru Kitapçığı (Çift Sütun veya Tek Sütun Büyük Punto)
    if (options.twoColumnLayout) {
      final packedPages = _packTwoColumnQuestionPages(
        items: items,
        options: options,
        dateLabel: dateLabel,
        theme: pdfTheme,
        regularFont: fonts.regular,
        boldFont: fonts.bold,
        contentWidth: contentWidth,
        colWidth: colWidth,
      );
      for (var p = 0; p < packedPages.length; p++) {
        if (p > 0) {
          bodyChildren.add(pw.NewPage());
        }
        bodyChildren.add(packedPages[p]);
      }
    } else {
      bodyChildren.add(
        _buildCoverHeader(
          options: options,
          questionCount: items.length,
          dateLabel: dateLabel,
          isSingleColumn: true,
        ),
      );
      for (var i = 0; i < items.length; i++) {
        bodyChildren.add(
          _buildQuestionBlock(
            question: items[i],
            index: i,
            colWidth: colWidth,
            regularFont: fonts.regular,
            boldFont: fonts.bold,
            twoColumn: false,
          ),
        );
      }
    }

    // 2. Bölüm: Kodlamalı Optik Cevap Formu & Cevap Anahtarı
    if (options.includeOpticalSheet || options.includeAnswerKey) {
      bodyChildren.add(pw.NewPage());
      if (options.includeOpticalSheet) {
        bodyChildren.add(
          _buildOpticalSheet(
            questionCount: items.length,
            options: options,
            dateLabel: dateLabel,
            contentWidth: contentWidth,
          ),
        );
      }
      if (options.includeAnswerKey) {
        bodyChildren.add(
          _buildAnswerKeySection(questions: items, contentWidth: contentWidth),
        );
      }
    }

    // 3. Bölüm: Çözümler & ÖSYM Çeldirici Tuzağı Analizleri
    if (options.includeSolutionsAndTraps) {
      bodyChildren.add(pw.NewPage());
      bodyChildren.add(_buildSolutionsBanner());
      for (var i = 0; i < items.length; i++) {
        bodyChildren.add(
          _buildSolutionBlock(
            question: items[i],
            index: i,
            twoColumn: options.twoColumnLayout,
          ),
        );
      }
    }

    final shortTitle = formatMathTextForPdf(options.title);
    final clippedFooterTitle = shortTitle.length > 62
        ? shortTitle.substring(0, 62)
        : shortTitle;

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        theme: pdfTheme,
        margin: const pw.EdgeInsets.fromLTRB(
          _marginX,
          _marginTop,
          _marginX,
          _marginBottom,
        ),
        maxPages: 250,
        header: (ctx) {
          if (options.twoColumnLayout || ctx.pageNumber == 1) {
            return pw.SizedBox.shrink();
          }
          return _buildContinuationHeader(options: options);
        },
        footer: (ctx) => pw.Container(
          padding: const pw.EdgeInsets.only(top: 6),
          decoration: const pw.BoxDecoration(
            border: pw.Border(
              top: pw.BorderSide(color: _colorRule, width: 0.6),
            ),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                'sinavist.com.tr  ·  $clippedFooterTitle',
                style: const pw.TextStyle(fontSize: 7.5, color: _colorMuted),
              ),
              pw.Text(
                'Sayfa ${ctx.pageNumber} / ${ctx.pagesCount}',
                style: const pw.TextStyle(
                  fontSize: 7.8,
                  fontWeight: pw.FontWeight.bold,
                  color: _colorInk,
                ),
              ),
            ],
          ),
        ),
        build: (_) => bodyChildren,
      ),
    );

    final bytes = await doc.save();
    return GeneratedTestPdf(
      bytes: bytes,
      pageCount: doc.document.pdfPageList.pages.length,
      questionCount: items.length,
      truncatedCount: clamped.truncatedCount,
      fileName: buildFileName(options.title),
    );
  }

  /// Telefon ve tabletlerde sistem paylaşım penceresini açar.
  static Future<bool> sharePdf(GeneratedTestPdf generated) {
    return Printing.sharePdf(
      bytes: generated.bytes,
      filename: generated.fileName,
    );
  }

  /// Telefon ve tabletlerde sistem yazdırma / PDF önizleme diyalogunu açar.
  static Future<bool> printPdf(GeneratedTestPdf generated) {
    return Printing.layoutPdf(
      onLayout: (_) async => generated.bytes,
      name: generated.fileName,
      format: PdfPageFormat.a4,
    );
  }

  // -------------------------------------------------------------------------
  // Sayfa ve Blok Oluşturucular

  static double _measureWidgetHeight({
    required pw.Widget widget,
    required double maxWidth,
    required pw.ThemeData theme,
  }) {
    final scratchDoc = pw.Document(theme: theme);
    final scratchPage = PdfPage(
      scratchDoc.document,
      pageFormat: PdfPageFormat.a4,
    );
    final canvas = scratchPage.getGraphics();
    final ctx = pw.Context(
      document: scratchDoc.document,
      page: scratchPage,
      canvas: canvas,
    ).inheritFromAll(<pw.Inherited>[theme]);
    widget.layout(ctx, pw.BoxConstraints(maxWidth: maxWidth));
    return widget.box?.height ?? 0;
  }

  static List<pw.Widget> _packTwoColumnQuestionPages({
    required List<Question> items,
    required TestPdfOptions options,
    required String dateLabel,
    required pw.ThemeData theme,
    required pw.Font regularFont,
    required pw.Font boldFont,
    required double contentWidth,
    required double colWidth,
  }) {
    // Footer için yaklaşık 24pt güvenli pay bırakıyoruz.
    final totalPageContentHeight =
        PdfPageFormat.a4.height - _marginTop - _marginBottom - 26;

    final coverHeaderHeight = _measureWidgetHeight(
      widget: _buildCoverHeader(
        options: options,
        questionCount: items.length,
        dateLabel: dateLabel,
        isSingleColumn: false,
      ),
      maxWidth: contentWidth,
      theme: theme,
    );

    final contHeaderHeight = _measureWidgetHeight(
      widget: _buildContinuationHeader(options: options),
      maxWidth: contentWidth,
      theme: theme,
    );

    final blockHeights = <double>[
      for (var i = 0; i < items.length; i++)
        _measureWidgetHeight(
          widget: _buildQuestionBlock(
            question: items[i],
            index: i,
            colWidth: colWidth,
            regularFont: regularFont,
            boldFont: boldFont,
            twoColumn: true,
          ),
          maxWidth: colWidth,
          theme: theme,
        ),
    ];

    final pages = <pw.Widget>[];
    var qIdx = 0;
    var pageIdx = 0;

    while (qIdx < items.length) {
      final isFirstPage = pageIdx == 0;
      final headerWidget = isFirstPage
          ? _buildCoverHeader(
              options: options,
              questionCount: items.length,
              dateLabel: dateLabel,
              isSingleColumn: false,
            )
          : _buildContinuationHeader(options: options);
      final headerH = isFirstPage ? coverHeaderHeight : contHeaderHeight;
      final colMaxH = math.max(120.0, totalPageContentHeight - headerH - 4);

      final leftWidgets = <pw.Widget>[];
      var leftUsed = 0.0;
      while (qIdx < items.length) {
        final h = blockHeights[qIdx];
        if (leftWidgets.isNotEmpty && leftUsed + h > colMaxH) break;
        leftWidgets.add(
          _buildQuestionBlock(
            question: items[qIdx],
            index: qIdx,
            colWidth: colWidth,
            regularFont: regularFont,
            boldFont: boldFont,
            twoColumn: true,
          ),
        );
        leftUsed += h;
        qIdx++;
      }

      final rightWidgets = <pw.Widget>[];
      var rightUsed = 0.0;
      while (qIdx < items.length) {
        final h = blockHeights[qIdx];
        if (rightWidgets.isNotEmpty && rightUsed + h > colMaxH) break;
        rightWidgets.add(
          _buildQuestionBlock(
            question: items[qIdx],
            index: qIdx,
            colWidth: colWidth,
            regularFont: regularFont,
            boldFont: boldFont,
            twoColumn: true,
          ),
        );
        rightUsed += h;
        qIdx++;
      }

      final dividerHeight = math.max(leftUsed, rightUsed);
      pages.add(
        pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            headerWidget,
            pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.SizedBox(
                  width: colWidth,
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                    children: leftWidgets,
                  ),
                ),
                pw.Container(
                  width: _columnGutter,
                  alignment: pw.Alignment.topCenter,
                  child: pw.Container(
                    width: 0.6,
                    height: math.max(20, dividerHeight - 6),
                    color: _colorRule,
                  ),
                ),
                pw.SizedBox(
                  width: colWidth,
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                    children: rightWidgets,
                  ),
                ),
              ],
            ),
          ],
        ),
      );
      pageIdx++;
    }

    return pages;
  }

  static pw.Widget _buildCoverHeader({
    required TestPdfOptions options,
    required int questionCount,
    required String dateLabel,
    required bool isSingleColumn,
  }) {
    final scopeText = formatMathTextForPdf(
      options.examScopeLabel.isEmpty ? 'KPSS B Grubu' : options.examScopeLabel,
    );
    final titleText = formatMathTextForPdf(options.title);
    final layoutTag = isSingleColumn ? 'Büyük Punto A4' : 'Çift Sütun A4';

    return pw.Container(
      margin: const pw.EdgeInsets.only(bottom: 12),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Container(height: 3.5, color: _colorCobalt),
          pw.SizedBox(height: 8),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              pw.Row(
                mainAxisSize: pw.MainAxisSize.min,
                children: [
                  pw.Text(
                    'SINAVİST',
                    style: const pw.TextStyle(
                      fontSize: 13,
                      fontWeight: pw.FontWeight.bold,
                      color: _colorCobalt,
                    ),
                  ),
                  pw.SizedBox(width: 8),
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2.5,
                    ),
                    decoration: pw.BoxDecoration(
                      color: _colorSurface,
                      border: pw.Border.all(color: _colorRule, width: 0.7),
                    ),
                    child: pw.Text(
                      scopeText,
                      style: const pw.TextStyle(
                        fontSize: 8,
                        fontWeight: pw.FontWeight.bold,
                        color: _colorInk,
                      ),
                    ),
                  ),
                ],
              ),
              pw.Text(
                '$questionCount Soru  ·  $dateLabel  ·  $layoutTag',
                style: const pw.TextStyle(fontSize: 8.2, color: _colorMuted),
              ),
            ],
          ),
          pw.SizedBox(height: 7),
          pw.Text(
            titleText,
            maxLines: 2,
            style: const pw.TextStyle(
              fontSize: 13.5,
              fontWeight: pw.FontWeight.bold,
              color: _colorInk,
            ),
          ),
          pw.SizedBox(height: 7),
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            decoration: pw.BoxDecoration(
              color: _colorSurface,
              border: pw.Border.all(color: _colorRule, width: 0.7),
            ),
            child: pw.Text(
              'Ad Soyad: ___________________________________    Doğru: _____   Yanlış: _____   Net: _____',
              style: const pw.TextStyle(fontSize: 8.1, color: _colorMuted),
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _buildContinuationHeader({required TestPdfOptions options}) {
    final titleText = formatMathTextForPdf(options.title);
    final clipped = titleText.length > 56
        ? '${titleText.substring(0, 56)}…'
        : titleText;
    final scopeText = formatMathTextForPdf(options.examScopeLabel);

    return pw.Container(
      margin: const pw.EdgeInsets.only(bottom: 10),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Container(height: 2, color: _colorCobalt),
          pw.SizedBox(height: 5),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                'SINAVİST  ·  $clipped',
                style: const pw.TextStyle(
                  fontSize: 8,
                  fontWeight: pw.FontWeight.bold,
                  color: _colorMuted,
                ),
              ),
              pw.Text(
                scopeText,
                style: const pw.TextStyle(fontSize: 8, color: _colorMuted),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static pw.Widget _buildQuestionBlock({
    required Question question,
    required int index,
    required double colWidth,
    required pw.Font regularFont,
    required pw.Font boldFont,
    required bool twoColumn,
  }) {
    final fontSize = twoColumn ? 8.9 : 11.2;
    final lineSpacing = twoColumn ? 2.2 : 3.2;
    final stemText = formatMathTextForPdf(question.text);
    final svgWidget = _buildSafeSvgBox(
      rawSvg: question.figureSvg,
      maxWidth: colWidth,
      maxHeight: twoColumn ? 96 : 132,
      regularFont: regularFont,
      boldFont: boldFont,
    );

    final optionCount = math.min(5, question.options.length);

    return pw.Container(
      margin: pw.EdgeInsets.only(bottom: twoColumn ? 9.5 : 12.5),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Text(
            '${index + 1}. $stemText',
            style: pw.TextStyle(
              fontSize: fontSize,
              fontWeight: pw.FontWeight.bold,
              color: _colorInk,
              lineSpacing: lineSpacing,
            ),
          ),
          if (svgWidget != null) ...[pw.SizedBox(height: 5), svgWidget],
          pw.SizedBox(height: 4),
          for (var o = 0; o < optionCount; o++)
            pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 2.2),
              child: pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.SizedBox(
                    width: 17,
                    child: pw.Text(
                      '${kPdfOptionLetters[o]})',
                      style: pw.TextStyle(
                        fontSize: fontSize,
                        fontWeight: pw.FontWeight.bold,
                        color: _colorCobalt,
                      ),
                    ),
                  ),
                  pw.Expanded(
                    child: pw.Text(
                      formatMathTextForPdf(question.options[o]),
                      style: pw.TextStyle(
                        fontSize: fontSize,
                        color: _colorInk,
                        lineSpacing: lineSpacing,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  static pw.Widget? _buildSafeSvgBox({
    required String? rawSvg,
    required double maxWidth,
    required double maxHeight,
    required pw.Font regularFont,
    required pw.Font boldFont,
  }) {
    if (rawSvg == null || !isSafeFigureSvg(rawSvg)) return null;
    try {
      final normalizedSvg = rawSvg.replaceAll('currentColor', '#0F172A');
      final aspect = figureSvgAspectRatio(normalizedSvg) ?? 1.5;
      final availW = math.max(40.0, maxWidth - 16);
      final availH = math.max(40.0, maxHeight - 16);
      var drawW = availW;
      var drawH = drawW / aspect;
      if (drawH > availH) {
        drawH = availH;
        drawW = drawH * aspect;
      }

      return pw.Container(
        padding: const pw.EdgeInsets.all(6),
        decoration: pw.BoxDecoration(
          color: _colorSurface,
          border: pw.Border.all(color: _colorRule, width: 0.6),
        ),
        alignment: pw.Alignment.center,
        child: pw.SvgImage(
          svg: normalizedSvg,
          width: drawW,
          height: drawH,
          fit: pw.BoxFit.contain,
          customFontLookup: (family, style, weight) {
            return weight.toLowerCase().contains('bold')
                ? boldFont
                : regularFont;
          },
        ),
      );
    } catch (_) {
      return null;
    }
  }

  static pw.Widget _buildOpticalSheet({
    required int questionCount,
    required TestPdfOptions options,
    required String dateLabel,
    required double contentWidth,
  }) {
    final cols = questionCount <= 15
        ? 1
        : questionCount <= 40
        ? 2
        : questionCount <= 90
        ? 3
        : 4;
    final rowsPerCol = (questionCount / cols).ceil();
    const colGap = 10.0;
    final colW = math.min(165.0, (contentWidth - colGap * (cols - 1)) / cols);
    final rowPadV = rowsPerCol > 25 ? 1.8 : 2.8;
    final bubbleSize = rowsPerCol > 25 ? 10.5 : 11.8;
    final titleText = formatMathTextForPdf(options.title);

    return pw.Container(
      margin: const pw.EdgeInsets.only(bottom: 16),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Container(height: 3, color: _colorCobalt),
          pw.SizedBox(height: 8),
          pw.Text(
            'KODLAMALI OPTİK CEVAP FORMU',
            style: const pw.TextStyle(
              fontSize: 12.5,
              fontWeight: pw.FontWeight.bold,
              color: _colorCobalt,
            ),
          ),
          pw.SizedBox(height: 2),
          pw.Text(
            '$titleText  ·  $questionCount Soru  ·  $dateLabel',
            maxLines: 1,
            style: const pw.TextStyle(fontSize: 8.5, color: _colorMuted),
          ),
          pw.SizedBox(height: 8),
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: pw.BoxDecoration(
              color: _colorSurface,
              border: pw.Border.all(color: _colorRule, width: 0.7),
            ),
            child: pw.Text(
              'Ad Soyad: _____________________________   Süre: _____ dk   4 Yanlış 1 Doğruyu Götürür (Net = D - Y/4)',
              style: const pw.TextStyle(fontSize: 8.1, color: _colorInk),
            ),
          ),
          pw.SizedBox(height: 12),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              for (var c = 0; c < cols; c++) ...[
                if (c > 0) pw.SizedBox(width: colGap),
                if (c * rowsPerCol < questionCount)
                  pw.Container(
                    width: colW,
                    decoration: pw.BoxDecoration(
                      border: pw.Border.all(color: _colorRule, width: 0.8),
                    ),
                    child: pw.Column(
                      children: [
                        pw.Container(
                          padding: const pw.EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 3.5,
                          ),
                          decoration: const pw.BoxDecoration(
                            color: _colorSurface,
                            border: pw.Border(
                              bottom: pw.BorderSide(
                                color: _colorRule,
                                width: 0.6,
                              ),
                            ),
                          ),
                          child: pw.Row(
                            children: [
                              pw.SizedBox(
                                width: 19,
                                child: pw.Text(
                                  'No',
                                  style: const pw.TextStyle(
                                    fontSize: 7.4,
                                    fontWeight: pw.FontWeight.bold,
                                    color: _colorMuted,
                                  ),
                                ),
                              ),
                              for (final letter in kPdfOptionLetters)
                                pw.Expanded(
                                  child: pw.Center(
                                    child: pw.Text(
                                      letter,
                                      style: const pw.TextStyle(
                                        fontSize: 7.4,
                                        fontWeight: pw.FontWeight.bold,
                                        color: _colorCobalt,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        for (var r = 0; r < rowsPerCol; r++)
                          if (c * rowsPerCol + r < questionCount)
                            pw.Container(
                              color: r.isOdd ? _colorZebra : PdfColors.white,
                              padding: pw.EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: rowPadV,
                              ),
                              child: pw.Row(
                                children: [
                                  pw.SizedBox(
                                    width: 19,
                                    child: pw.Text(
                                      (c * rowsPerCol + r + 1)
                                          .toString()
                                          .padLeft(2, '0'),
                                      style: const pw.TextStyle(
                                        fontSize: 7.6,
                                        fontWeight: pw.FontWeight.bold,
                                        color: _colorInk,
                                      ),
                                    ),
                                  ),
                                  for (final letter in kPdfOptionLetters)
                                    pw.Expanded(
                                      child: pw.Center(
                                        child: pw.Container(
                                          width: bubbleSize,
                                          height: bubbleSize,
                                          alignment: pw.Alignment.center,
                                          decoration: pw.BoxDecoration(
                                            shape: pw.BoxShape.circle,
                                            color: PdfColors.white,
                                            border: pw.Border.all(
                                              color: _colorMuted,
                                              width: 0.75,
                                            ),
                                          ),
                                          child: pw.Text(
                                            letter,
                                            style: const pw.TextStyle(
                                              fontSize: 6.0,
                                              color: _colorMuted,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                      ],
                    ),
                  ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  static pw.Widget _buildAnswerKeySection({
    required List<Question> questions,
    required double contentWidth,
  }) {
    const itemsPerRow = 10;
    final rowCount = (questions.length / itemsPerRow).ceil();
    final cellW = contentWidth / itemsPerRow;

    return pw.Container(
      margin: const pw.EdgeInsets.only(top: 4),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Container(height: 2.5, color: _colorEmerald),
          pw.SizedBox(height: 8),
          pw.Text(
            'CEVAP ANAHTARI',
            style: const pw.TextStyle(
              fontSize: 11,
              fontWeight: pw.FontWeight.bold,
              color: _colorEmerald,
            ),
          ),
          pw.SizedBox(height: 8),
          for (var r = 0; r < rowCount; r++)
            pw.Row(
              children: [
                for (var c = 0; c < itemsPerRow; c++)
                  if (r * itemsPerRow + c < questions.length)
                    pw.Container(
                      width: cellW,
                      height: 17,
                      alignment: pw.Alignment.center,
                      decoration: pw.BoxDecoration(
                        color: r.isEven ? _colorEmeraldBg : PdfColors.white,
                        border: pw.Border.all(color: _colorRule, width: 0.55),
                      ),
                      child: pw.Text(
                        '${r * itemsPerRow + c + 1}-${_answerLetter(questions[r * itemsPerRow + c].correctIndex)}',
                        style: const pw.TextStyle(
                          fontSize: 7.9,
                          fontWeight: pw.FontWeight.bold,
                          color: _colorInk,
                        ),
                      ),
                    )
                  else
                    pw.SizedBox(width: cellW, height: 17),
              ],
            ),
        ],
      ),
    );
  }

  static String _answerLetter(int correctIndex) {
    if (correctIndex >= 0 && correctIndex < kPdfOptionLetters.length) {
      return kPdfOptionLetters[correctIndex];
    }
    return '?';
  }

  static pw.Widget _buildSolutionsBanner() {
    return pw.Container(
      margin: const pw.EdgeInsets.only(bottom: 12),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Container(height: 3, color: _colorAmber),
          pw.SizedBox(height: 8),
          pw.Text(
            'ÇÖZÜMLER & ÖSYM ÇELDİRİCİ TUZAĞI ANALİZLERİ',
            style: const pw.TextStyle(
              fontSize: 11,
              fontWeight: pw.FontWeight.bold,
              color: _colorInk,
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _buildSolutionBlock({
    required Question question,
    required int index,
    required bool twoColumn,
  }) {
    final fontSize = twoColumn ? 8.6 : 10.0;
    final correctLetter = _answerLetter(question.correctIndex);
    final rawExp = question.explanation.trim().isEmpty
        ? 'Bu soru için çözüm açıklaması hazırlanıyor.'
        : question.explanation;
    final expText = formatMathTextForPdf(rawExp);
    final trapText =
        question.distractorTrap != null &&
            question.distractorTrap!.trim().isNotEmpty
        ? formatMathTextForPdf(question.distractorTrap)
        : '';

    return pw.Container(
      margin: const pw.EdgeInsets.only(bottom: 9),
      padding: const pw.EdgeInsets.only(bottom: 7),
      decoration: const pw.BoxDecoration(
        border: pw.Border(bottom: pw.BorderSide(color: _colorRule, width: 0.4)),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Text(
            'Soru ${index + 1} · Doğru Cevap: $correctLetter',
            style: pw.TextStyle(
              fontSize: fontSize + 0.4,
              fontWeight: pw.FontWeight.bold,
              color: _colorEmerald,
            ),
          ),
          pw.SizedBox(height: 3),
          pw.Text(
            expText,
            style: pw.TextStyle(
              fontSize: fontSize,
              color: _colorInk,
              lineSpacing: 2.2,
            ),
          ),
          if (trapText.isNotEmpty) ...[
            pw.SizedBox(height: 4),
            pw.Container(
              padding: const pw.EdgeInsets.fromLTRB(8, 5, 8, 5),
              decoration: const pw.BoxDecoration(
                color: _colorAmberBg,
                border: pw.Border(
                  top: pw.BorderSide(color: _colorAmberBorder, width: 0.7),
                  right: pw.BorderSide(color: _colorAmberBorder, width: 0.7),
                  bottom: pw.BorderSide(color: _colorAmberBorder, width: 0.7),
                  left: pw.BorderSide(color: _colorAmber, width: 2.5),
                ),
              ),
              child: pw.Text(
                'ÖSYM Çeldirici Tuzağı: $trapText',
                style: pw.TextStyle(
                  fontSize: fontSize - 0.3,
                  color: _colorAmber,
                  lineSpacing: 2.0,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
