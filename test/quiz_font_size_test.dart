import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sinavist/features/quiz/data/models/quiz_mode.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sinavist/features/profile/data/user_preferences_notifier.dart';
import 'package:sinavist/features/quiz/data/models/quiz_font_size.dart';

void main() {
  cloudPrefSyncTests();
  group('Soru yazı boyutu (web ile eşlenik)', () {
    test('Büyük = yüksek okunabilirlik; diğerleri değil', () {
      expect(
        const UserPreferencesState(quizFontSize: QuizFontSize.large)
            .highReadabilityMode,
        isTrue,
      );
      expect(const UserPreferencesState().highReadabilityMode, isFalse);
      expect(
        const UserPreferencesState(quizFontSize: QuizFontSize.compact)
            .highReadabilityMode,
        isFalse,
      );
    });

    test('JSON gidiş-dönüş ve eski kayıt uyumluluğu', () {
      final saved = const UserPreferencesState(
        quizFontSize: QuizFontSize.compact,
      ).toJson();
      expect(
        UserPreferencesState.fromJson(saved).quizFontSize,
        QuizFontSize.compact,
      );
      // Eski sürümde yalnızca highReadabilityMode vardı.
      final legacy = <String, dynamic>{'highReadabilityMode': true};
      expect(
        UserPreferencesState.fromJson(legacy).quizFontSize,
        QuizFontSize.large,
      );
      expect(
        UserPreferencesState.fromJson(<String, dynamic>{}).quizFontSize,
        QuizFontSize.standard,
      );
    });
  });
}

// Hesap tercihi eşitleme: web `user_metadata.quiz_font_size` / `default_quiz_mode`.
void cloudPrefSyncTests() {
  group('Bulut tercihleri (web ile ortak)', () {
    test('buluttaki yazı boyutu ve çözüm modu yüklenir', () async {
      SharedPreferences.setMockInitialValues({});
      final container = ProviderContainer();
      addTearDown(container.dispose);
      await container
          .read(userPreferencesProvider.notifier)
          .loadFromCloud(
            accountKey: 'a@b.com',
            cloudPrefsOverride: {
              'has_completed_onboarding': true,
              'quiz_font_size': 'compact',
              'default_quiz_mode': 'exam',
            },
          );
      final prefs = container.read(userPreferencesProvider);
      expect(prefs.quizFontSize, QuizFontSize.compact);
      expect(prefs.defaultQuizMode, QuizMode.exam);
    });

    test('yalnızca eski high_readability_mode varsa Büyük sayılır', () async {
      SharedPreferences.setMockInitialValues({});
      final container = ProviderContainer();
      addTearDown(container.dispose);
      await container
          .read(userPreferencesProvider.notifier)
          .loadFromCloud(
            accountKey: 'c@d.com',
            cloudPrefsOverride: {
              'has_completed_onboarding': true,
              'high_readability_mode': true,
            },
          );
      expect(
        container.read(userPreferencesProvider).quizFontSize,
        QuizFontSize.large,
      );
    });

    test('bulutta tercih yoksa yerel değer korunur', () async {
      SharedPreferences.setMockInitialValues({});
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container
          .read(userPreferencesProvider.notifier)
          .setQuizFontSize(QuizFontSize.large);
      await container
          .read(userPreferencesProvider.notifier)
          .loadFromCloud(
            accountKey: 'e@f.com',
            cloudPrefsOverride: {'has_completed_onboarding': true},
          );
      expect(
        container.read(userPreferencesProvider).quizFontSize,
        QuizFontSize.large,
      );
    });
  });
}
