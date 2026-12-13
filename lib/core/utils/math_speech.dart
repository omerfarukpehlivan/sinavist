/// Matematik içeren metnin ekran okuyucuya okunacak Türkçe karşılığı
/// (`TASK-201`).
///
/// Davranış `docs/parity_fixtures/math_speech.json` ile tanımlıdır; web
/// (`src/domain/math-speech.ts`) aynı kuralları birebir uygular.
///
/// Web/Angular Karşılığı: `aria-label` üreten saf bir pipe.
library;

import 'package:sinavist/core/utils/math_text.dart';

const Map<String, String> _commandWords = {
  'cdot': 'çarpı',
  'times': 'çarpı',
  'div': 'bölü',
  'le': 'küçük eşittir',
  'leq': 'küçük eşittir',
  'ge': 'büyük eşittir',
  'geq': 'büyük eşittir',
  'ne': 'eşit değildir',
  'neq': 'eşit değildir',
  'approx': 'yaklaşık eşittir',
  'pm': 'artı eksi',
  'equiv': 'denktir',
  'in': 'elemanıdır',
  'notin': 'elemanı değildir',
  'cap': 'kesişim',
  'cup': 'birleşim',
  'setminus': 'fark',
  'subset': 'alt kümesidir',
  'Rightarrow': 'ise',
  'Leftrightarrow': 'ancak ve ancak',
  'rightarrow': 'ok',
  'to': 'ok',
  'Delta': 'delta',
  'pi': 'pi',
  'alpha': 'alfa',
  'beta': 'beta',
  'ldots': 've devamı',
  'cdots': 've devamı',
  'dots': 've devamı',
  'lfloor': 'tam değer',
  'rfloor': 'tam değer sonu',
  'lvert': 'mutlak değer',
  'rvert': 'mutlak değer sonu',
  'circ': 'derece',
  'infty': 'sonsuz',
};

const Map<String, String> _symbolWords = {
  '+': 'artı',
  '-': 'eksi',
  '=': 'eşittir',
  '<': 'küçüktür',
  '>': 'büyüktür',
  '/': 'bölü',
  '!': 'faktöriyel',
  '(': 'parantez aç',
  ')': 'parantez kapa',
};

/// `$...$` parçalarını sözle ifade eder; yazı parçaları aynen kalır.
String textToSpeech(String input) {
  if (!input.contains(r'$')) return input;
  return parseMathSegments(input)
      .map((s) => s.isMath ? ' ${texToSpeech(s.value)} ' : s.value)
      .join()
      .replaceAll(RegExp(r'[ \t]{2,}'), ' ')
      .replaceAllMapped(RegExp(r' ([,.;:?])'), (m) => m.group(1)!)
      .trim();
}

/// Tek bir LaTeX ifadesinin okunuşu.
String texToSpeech(String tex) => _SpeechParser(tex).read();

class _SpeechParser {
  _SpeechParser(this.source);

  final String source;
  int _at = 0;
  final List<String> _words = [];
  bool _insideAbsolute = false;

  String read() {
    while (_at < source.length) {
      _next();
    }
    return _words.join(' ').replaceAll(RegExp(r' {2,}'), ' ').trim();
  }

  /// Süslü parantezli grubu (veya tek karakteri / komutu) ham olarak alır.
  String _group([String open = '{', String close = '}']) {
    while (_at < source.length && source[_at] == ' ') {
      _at++;
    }
    if (_at >= source.length) return '';
    if (source[_at] != open) {
      if (source[_at] == r'\') {
        final start = _at++;
        while (_at < source.length && _isLetter(source[_at])) {
          _at++;
        }
        return source.substring(start, _at);
      }
      return source[_at++];
    }
    var depth = 0;
    final start = _at + 1;
    for (; _at < source.length; _at++) {
      if (source[_at] == r'\') {
        _at++;
      } else if (source[_at] == open) {
        depth++;
      } else if (source[_at] == close && --depth == 0) {
        return source.substring(start, _at++);
      }
    }
    return source.substring(start);
  }

  static bool _isLetter(String c) => RegExp(r'[a-zA-Z]').hasMatch(c);

  static bool _isSimple(String spoken) => !spoken.contains(' ');

  void _next() {
    final c = source[_at];
    if (c == r'\') {
      _command();
    } else if (c == '^') {
      _at++;
      final raw = _group();
      if (raw == r'\circ') {
        _words.add('derece');
        return;
      }
      final power = texToSpeech(raw);
      if (power == '2') {
        _words.add('kare');
      } else if (power == '3') {
        _words.add('küp');
      } else {
        _words.add(_isSimple(power) ? 'üssü $power' : 'üssü $power, üs sonu');
      }
    } else if (c == '_') {
      _at++;
      _words.add('alt indis ${texToSpeech(_group())}');
    } else if (c == '{' || c == '}') {
      _at++;
    } else if (c == '|') {
      _at++;
      _words.add(_insideAbsolute ? 'mutlak değer sonu' : 'mutlak değer');
      _insideAbsolute = !_insideAbsolute;
    } else if (c == ' ' || c == '&' || c == '~') {
      _at++;
    } else if (RegExp(r'[0-9]').hasMatch(c)) {
      final match = RegExp(r'[0-9]+([.,][0-9]+)?').matchAsPrefix(source, _at)!;
      _at = match.end;
      _words.add(match.group(0)!);
    } else if (_isLetter(c)) {
      final match = RegExp(r'[a-zA-Z]+').matchAsPrefix(source, _at)!;
      _at = match.end;
      _words.add(match.group(0)!);
    } else {
      _at++;
      _words.add(_symbolWords[c] ?? c);
    }
  }

  void _command() {
    _at++;
    if (_at >= source.length) return;
    if (!_isLetter(source[_at])) {
      final escaped = source[_at++];
      if (escaped == '%') {
        _percent();
      } else if (escaped == '{') {
        _words.add('küme aç');
      } else if (escaped == '}') {
        _words.add('küme kapa');
      } else if (escaped == '|') {
        _words.add('mutlak değer');
      }
      return;
    }
    final start = _at;
    while (_at < source.length && _isLetter(source[_at])) {
      _at++;
    }
    final name = source.substring(start, _at);
    switch (name) {
      case 'frac' || 'dfrac' || 'tfrac':
        final top = texToSpeech(_group());
        final bottom = texToSpeech(_group());
        _words.add(
          _isSimple(top) && _isSimple(bottom)
              ? '$top bölü $bottom'
              : 'kesir, pay $top, payda $bottom, kesir sonu',
        );
      case 'sqrt':
        final degree = _at < source.length && source[_at] == '['
            ? texToSpeech(_group('[', ']'))
            : null;
        final body = texToSpeech(_group());
        final root = degree == null ? 'karekök' : '$degree. dereceden kök';
        _words.add(
          _isSimple(body) ? '$root $body' : '$root içinde $body, kök sonu',
        );
      case 'binom':
        final n = texToSpeech(_group());
        final k = texToSpeech(_group());
        _words.add('kombinasyon $n, $k');
      case 'overline':
        _words.add('üstü çizgili ${texToSpeech(_group())}');
      case 'text' || 'textbf' || 'mathrm':
        _words.add(_group().trim());
      case 'mathbb':
        _words.add('${_group()} kümesi');
      default:
        final word = _commandWords[name];
        if (word != null) _words.add(word);
    }
  }

  /// `20\%` ve `\%20` ikisi de "yüzde 20" okunur.
  void _percent() {
    final next = RegExp(r' *([0-9]+([.,][0-9]+)?)').matchAsPrefix(source, _at);
    if (next != null) {
      _at = next.end;
      _words.add('yüzde ${next.group(1)}');
    } else if (_words.isNotEmpty && RegExp(r'^[0-9]').hasMatch(_words.last)) {
      _words.add('yüzde ${_words.removeLast()}');
    } else {
      _words.add('yüzde');
    }
  }
}
