import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sinavist/app/theme.dart';
import 'package:sinavist/features/profile/data/achievement_celebration_store.dart';
import 'package:sinavist/features/profile/data/models/achievement_badge.dart';
import 'package:sinavist/features/profile/presentation/widgets/achievement_celebration_dialog.dart';
import 'package:shared_preferences/shared_preferences.dart';

List<AchievementBadge> _badges(int solved) => AchievementBadge.evaluate(
  AchievementInput(totalSolved: solved, totalCorrect: solved),
);

void main() {
  group('AchievementCelebrationStore', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('ilk çalıştırmada mevcut rozetler sessizce işaretlenir', () async {
      final fresh = await AchievementCelebrationStore.takeNewlyUnlocked(
        scope: 'u1',
        badges: _badges(150),
      );
      expect(fresh, isEmpty);
    });

    test('sonradan açılan rozet yalnızca bir kez döner', () async {
      await AchievementCelebrationStore.takeNewlyUnlocked(
        scope: 'u1',
        badges: _badges(10),
      );
      final first = await AchievementCelebrationStore.takeNewlyUnlocked(
        scope: 'u1',
        badges: _badges(120),
      );
      expect(first.map((b) => b.id), contains('volume_100'));
      final again = await AchievementCelebrationStore.takeNewlyUnlocked(
        scope: 'u1',
        badges: _badges(120),
      );
      expect(again, isEmpty);
    });

    test('hesaplar birbirinden bağımsızdır', () async {
      await AchievementCelebrationStore.takeNewlyUnlocked(
        scope: 'u1',
        badges: _badges(10),
      );
      final other = await AchievementCelebrationStore.takeNewlyUnlocked(
        scope: 'u2',
        badges: _badges(120),
      );
      expect(other, isEmpty, reason: 'u2 için ilk çalıştırma sessizdir');
    });
  });

  group('AchievementCelebrationDialog', () {
    testWidgets('Tebrikler penceresi rozet adını gösterir ve sırayla ilerler', (
      tester,
    ) async {
      final unlocked = _badges(120).where((b) => b.isUnlocked).take(2).toList();
      expect(unlocked.length, 2);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => AchievementCelebrationDialog.showSequence(
                    context,
                    unlocked,
                  ),
                  child: const Text('aç'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('aç'));
      await tester.pumpAndSettle();

      expect(find.text('Tebrikler!'), findsOneWidget);
      expect(
        find.text('${unlocked[0].displayTitle} rozetini kazandınız.'),
        findsOneWidget,
      );
      expect(find.text('1 / 2 yeni rozet'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey('achievement_celebration_ok')),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('${unlocked[1].displayTitle} rozetini kazandınız.'),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const ValueKey('achievement_celebration_ok')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Tebrikler!'), findsNothing);
    });
  });
}
