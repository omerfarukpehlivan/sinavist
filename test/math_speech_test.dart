import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sinavist/core/utils/math_speech.dart';

/// `TASK-201`: Ekran okuyucu okunuşu mobil ve webde aynıdır.
void main() {
  final fixture = jsonDecode(
    File('docs/parity_fixtures/math_speech.json').readAsStringSync(),
  ) as Map<String, dynamic>;

  for (final c in (fixture['cases'] as List).cast<Map<String, dynamic>>()) {
    test('Okunuş: ${c['input']}', () {
      expect(textToSpeech(c['input'] as String), c['expected']);
    });
  }
}
