import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sinavist/features/home/data/home_greeting.dart';

void main() {
  group('HomeGreeting saate göre selam', () {
    test('05:00–11:59 Günaydın, 12:00–17:59 Hoş geldiniz, 18:00–04:59 İyi akşamlar', () {
      String at(int hour, [int minute = 0]) =>
          HomeGreeting.salutationFor(DateTime(2026, 12, 3, hour, minute));

      expect(at(5), 'Günaydın');
      expect(at(11, 59), 'Günaydın');
      expect(at(12), 'Hoş geldiniz');
      expect(at(17, 59), 'Hoş geldiniz');
      expect(at(18), 'İyi akşamlar');
      expect(at(23, 30), 'İyi akşamlar');
      expect(at(0), 'İyi akşamlar');
      expect(at(4, 59), 'İyi akşamlar');
    });
  });

  group('HomeGreeting hitap adı', () {
    test('Ad soyaddan yalnızca ilk adı alır', () {
      expect(HomeGreeting.firstNameFrom('Ömer Faruk Pehlivan'), 'Ömer');
      expect(HomeGreeting.firstNameFrom('  Zeynep  '), 'Zeynep');
    });

    test('İlk harfi Türkçe kurala göre büyütür', () {
      expect(HomeGreeting.firstNameFrom('irem'), 'İrem');
      expect(HomeGreeting.firstNameFrom('ılgaz'), 'Ilgaz');
      expect(HomeGreeting.firstNameFrom('çağrı'), 'Çağrı');
    });

    test(
      'Yer tutucu, e-posta veya kullanıcı adı gibi değerlerde ad kullanmaz',
      () {
        expect(HomeGreeting.firstNameFrom(null), isNull);
        expect(HomeGreeting.firstNameFrom(''), isNull);
        expect(HomeGreeting.firstNameFrom('Memur Adayı'), isNull);
        expect(
          HomeGreeting.firstNameFrom('Google ile Giriş Yapan Aday'),
          isNull,
        );
        expect(HomeGreeting.firstNameFrom('pehlivan.omer'), isNull);
        expect(HomeGreeting.firstNameFrom('aday_2027'), isNull);
        expect(HomeGreeting.firstNameFrom('ali@ornek.com'), isNull);
        expect(HomeGreeting.firstNameFrom('A'), isNull);
      },
    );
  });

  group('HomeGreeting.build', () {
    test('Ad varsa "Selam, Ad", yoksa yalnızca selam döner', () {
      final evening = DateTime(2026, 12, 3, 21, 15);
      expect(
        HomeGreeting.build(time: evening, displayName: 'Ömer Faruk'),
        'İyi akşamlar, Ömer',
      );
      expect(HomeGreeting.build(time: evening), 'İyi akşamlar');
      expect(
        HomeGreeting.build(
          time: DateTime(2026, 12, 3, 8),
          displayName: 'Memur Adayı',
        ),
        'Günaydın',
      );
    });
  });

  /// TASK-185 eşleniklik: web `src/domain/home-greeting.ts` aynı fixture ile test edilir.
  group('Eşleniklik: ana sayfa selamı (home_greeting.json)', () {
    final fixture = jsonDecode(
      File('docs/parity_fixtures/home_greeting.json').readAsStringSync(),
    ) as Map<String, dynamic>;

    for (final c
        in (fixture['salutations'] as List).cast<Map<String, dynamic>>()) {
      test('Selam ${c['hour']}:${c['minute']} → ${c['expected']}', () {
        final time = DateTime(2026, 1, 1, c['hour'] as int, c['minute'] as int);
        expect(HomeGreeting.salutationFor(time), c['expected']);
      });
    }

    for (final c
        in (fixture['firstNames'] as List).cast<Map<String, dynamic>>()) {
      test('İlk ad ${c['displayName']} → ${c['expected']}', () {
        expect(
          HomeGreeting.firstNameFrom(c['displayName'] as String?),
          c['expected'],
        );
      });
    }

    for (final c
        in (fixture['greetings'] as List).cast<Map<String, dynamic>>()) {
      test('Selam + ad → ${c['expected']}', () {
        final time = DateTime(2026, 1, 1, c['hour'] as int, c['minute'] as int);
        expect(
          HomeGreeting.build(
            time: time,
            displayName: c['displayName'] as String?,
          ),
          c['expected'],
        );
      });
    }
  });
}
