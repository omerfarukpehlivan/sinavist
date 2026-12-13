import 'package:flutter_test/flutter_test.dart';
import 'package:sinavist/core/utils/uuid_v4.dart';
import 'package:sinavist/features/stats/data/sync_outbox.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// TASK-187: Kalıcı gönderim kuyruğu (outbox) davranış testleri.
///
/// Web/Angular karşılığı: IndexedDB tabanlı bir "background sync" kuyruğunun
/// sıra, tekrar deneme ve kullanıcı ayrımı testleri.
void main() {
  const user = 'user-a';
  final outbox = SyncOutbox.instance;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await outbox.clearForTest();
  });

  test('uuid v4 biçimi geçerli ve benzersiz', () {
    final a = generateUuidV4();
    final b = generateUuidV4();
    expect(isUuid(a), isTrue);
    expect(a == b, isFalse);
    expect(a[14], '4');
    expect(isUuid('local-1'), isFalse);
  });

  test('oturum yoksa (misafir) kuyruğa hiçbir şey yazılmaz', () async {
    final queued = await outbox.enqueue('x', {'a': 1});
    expect(queued, isFalse);
    expect(await outbox.pendingOpsForTest(), isEmpty);
  });

  test(
    'işlemler diske yazılır, sırayla gönderilir ve başarıda silinir',
    () async {
      final sent = <String>[];
      outbox.setExecutor((op) async {
        sent.add(op.type);
        return OutboxOpResult(OutboxOpOutcome.done, {'type': op.type});
      });
      await outbox.enqueue('first', {}, userId: user);
      await outbox.enqueue('second', {}, userId: user);
      expect((await outbox.pendingOpsForTest()).length, 2);

      final results = await outbox.flush(userId: user);
      expect(sent, ['first', 'second']);
      expect(results.length, 2);
      expect(await outbox.pendingOpsForTest(), isEmpty);
    },
  );

  test(
    'geçici hatada işlem kalır ve sonraki işlemler sırayı korumak için bekler',
    () async {
      var fail = true;
      final sent = <String>[];
      outbox.setExecutor((op) async {
        sent.add(op.type);
        if (op.type == 'first' && fail) return OutboxOpResult.retry;
        return const OutboxOpResult(OutboxOpOutcome.done);
      });
      await outbox.enqueue('first', {}, userId: user);
      await outbox.enqueue('second', {}, userId: user);

      await outbox.flush(userId: user);
      expect(sent, ['first']);
      final pending = await outbox.pendingOpsForTest();
      expect(pending.map((o) => o.type), ['first', 'second']);
      expect(pending.first.attempts, 1);

      fail = false;
      await outbox.flush(userId: user);
      expect(sent, ['first', 'first', 'second']);
      expect(await outbox.pendingOpsForTest(), isEmpty);
    },
  );

  test(
    'kalıcı hata bırakılır, aynı anahtarlı eski işlem yenisiyle değişir',
    () async {
      outbox.setExecutor(
        (op) async => op.type == 'bad'
            ? OutboxOpResult.drop
            : const OutboxOpResult(OutboxOpOutcome.done),
      );
      await outbox.enqueue('draft', {'v': 1}, userId: user, dedupeKey: 'k');
      await outbox.enqueue('draft', {'v': 2}, userId: user, dedupeKey: 'k');
      await outbox.enqueue('bad', {}, userId: user);
      final pending = await outbox.pendingOpsForTest();
      expect(pending.length, 2);
      expect(pending.first.payload['v'], 2);

      await outbox.flush(userId: user);
      expect(await outbox.pendingOpsForTest(), isEmpty);
    },
  );

  test('başka kullanıcının işlemi gönderilmez ve kuyrukta kalır', () async {
    final sent = <String>[];
    outbox.setExecutor((op) async {
      sent.add(op.userId);
      return const OutboxOpResult(OutboxOpOutcome.done);
    });
    await outbox.enqueue('x', {}, userId: 'other');
    await outbox.enqueue('x', {}, userId: user);
    await outbox.flush(userId: user);
    expect(sent, [user]);
    final pending = await outbox.pendingOpsForTest();
    expect(pending.single.userId, 'other');
  });
}
