import 'package:flutter_test/flutter_test.dart';
import 'package:sinavist/features/mistakes/data/mistake_repository.dart';
import 'package:sinavist/features/quiz/data/models/question.dart';
import 'package:sinavist/features/quiz/data/question_repository.dart';
import 'package:sinavist/features/stats/data/cloud_sync_repository.dart';
import 'package:sinavist/features/stats/data/models/sync_bundle.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// `user_mistakes` anlık görüntüsü döndüren sahte bulut deposu (TASK-189).
class _FakeMistakeCloud extends CloudSyncRepository {
  const _FakeMistakeCloud(this.open, this.resolved);
  final List<Map<String, dynamic>> open;
  final List<Map<String, dynamic>> resolved;

  @override
  Future<
    ({List<Map<String, dynamic>> open, List<Map<String, dynamic>> resolved})?
  >
  fetchMistakeSnapshot({String? examScope}) async =>
      (open: open, resolved: resolved);

  @override
  Future<List<Map<String, dynamic>>> fetchUnresolvedMistakes() async =>
      throw StateError('user_mistakes varken eski log yolu çağrılmamalı');
}

class _NoNetworkQuestions extends QuestionRepository {
  const _NoNetworkQuestions();

  @override
  Future<List<Question>> fetchQuestionsByIds(List<String> ids) async =>
      const [];
}

Question _q(String id) => Question(
  id: id,
  lesson: 'Tarih',
  topic: 'Osmanlı',
  text: 'Soru $id',
  options: const ['A', 'B', 'C', 'D', 'E'],
  correctIndex: 0,
  explanation: 'Açıklama',
);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    const MistakeRepository().clearForTest();
  });

  test('Bulut daha yeniyse Leitner buluttan, yerel daha yeniyse yerelden; '
      'başka cihazda çözülen silinir', () async {
    const repo = MistakeRepository();
    final old = DateTime.utc(2026, 12, 1);
    repo.addMistake(_q('q_cloud_newer'), now: old);
    repo.addMistake(_q('q_local_newer'), now: DateTime.utc(2026, 12, 5, 12));
    repo.addMistake(_q('q_resolved'), now: old);

    await repo.hydrateFromCloud(
      const _NoNetworkQuestions(),
      const _FakeMistakeCloud(
        [
          {
            'question_id': 'q_cloud_newer',
            'review_box': 3,
            'next_review_at': '2026-12-12T09:00:00Z',
            'box4_streak': 0,
            'updated_at': '2026-12-04T09:00:00Z',
          },
          {
            'question_id': 'q_local_newer',
            'review_box': 4,
            'next_review_at': '2026-12-20T09:00:00Z',
            'box4_streak': 1,
            'updated_at': '2026-12-04T09:00:00Z',
          },
        ],
        [
          {'question_id': 'q_resolved', 'resolved_at': '2026-12-03T09:00:00Z'},
        ],
      ),
    );

    expect(repo.entryFor('q_cloud_newer')!.reviewBox, 3);
    expect(repo.entryFor('q_local_newer')!.reviewBox, 1);
    expect(repo.entryFor('q_resolved'), isNull);
  });

  test(
    'Açılış paketi etkinken değişmeyen bölümler için ağ yerine boş döner',
    () async {
      final bundle = SyncBundle.tryParse({
        'server_time': '2026-12-05T10:00:00Z',
        'scope': 'lisans_gygk',
        'unchanged': ['sessions'],
        'mistakes': {'open': [], 'resolved': []},
      })!;
      expect(bundle.has('sessions'), isFalse);
      expect(bundle.has('mistakes'), isTrue);
      expect(bundle.openMistakes, isEmpty);
    },
  );
}
