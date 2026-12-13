import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sinavist/features/current_affairs/data/current_affairs_repository.dart';
import 'package:sinavist/features/topic_lessons/data/topic_lesson_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    TopicLessonRepository.clearMemoryCache();
    CurrentAffairsRepository.clearMemoryCache();
  });

  group('TASK-182: Önbellek İsabeti ve Eşzamanlı İstek Tekilleştirme', () {
    test('TopicLessonRepository ikinci çağrıda ağa gitmez ve eşzamanlı iki çağrıda tek istek atar', () async {
      var remoteCallCount = 0;
      final gate = Completer<List<Map<String, dynamic>>>();

      final repo = TopicLessonRepository(
        remoteFetcherOverride: ({required lesson, required topic}) {
          remoteCallCount += 1;
          return gate.future;
        },
      );

      final f1 = repo.fetchUnits(
        lesson: 'Tarih',
        topic: 'İslamiyet Öncesi Türk Tarihi',
      );
      final f2 = repo.fetchUnits(
        lesson: 'Tarih',
        topic: 'İslamiyet Öncesi Türk Tarihi',
      );

      expect(remoteCallCount, equals(1));

      gate.complete([
        {
          'id': 'tarih.islamiyet_oncesi_turk_tarihi.01',
          'lesson': 'Tarih',
          'topic': 'İslamiyet Öncesi Türk Tarihi',
          'unit_order': 1,
          'title': 'Bölüm 1',
          'summary': 'Özet',
          'estimated_minutes': 5,
          'blocks': [
            {'type': 'paragraph', 'text': 'Test'},
          ],
          'exam_scopes': ['lisans_gygk'],
          'content_version': 1,
          'is_published': true,
        },
      ]);

      final res1 = await f1;
      final res2 = await f2;
      expect(res1.length, equals(1));
      expect(res2.length, equals(1));
      expect(remoteCallCount, equals(1));

      final res3 = await repo.fetchUnits(
        lesson: 'Tarih',
        topic: 'İslamiyet Öncesi Türk Tarihi',
      );
      expect(res3.length, equals(1));
      expect(remoteCallCount, equals(1));
    });

    test('CurrentAffairsRepository ikinci çağrıda ağa gitmez ve eşzamanlı iki çağrıda tek istek atar', () async {
      var remoteCallCount = 0;
      final gate = Completer<List<Map<String, dynamic>>>();

      final repo = CurrentAffairsRepository(
        remoteFetcherOverride: () {
          remoteCallCount += 1;
          return gate.future;
        },
      );

      final f1 = repo.fetchBulletins();
      final f2 = repo.fetchBulletins();

      expect(remoteCallCount, equals(1));

      gate.complete([
        {
          'id': 'ca_test_1',
          'year_month': '2026-07',
          'month_title': 'Temmuz 2026',
          'title': 'Test Başlık',
          'summary': 'Test özet',
          'category': 'kultur_sanat',
          'osym_tip': 'İpucu',
          'published_label': 'Temmuz 2026',
          'linked_tags': ['test'],
          'exam_scopes': ['lisans_gk'],
          'is_verified_official': true,
          'order_index': 1,
        },
      ]);

      final b1 = await f1;
      final b2 = await f2;
      expect(b1, isNotEmpty);
      expect(b2, isNotEmpty);
      expect(remoteCallCount, equals(1));

      final b3 = await repo.fetchBulletins();
      expect(b3, isNotEmpty);
      expect(remoteCallCount, equals(1));
    });
  });
}
