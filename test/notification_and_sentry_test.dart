import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sinavist/core/services/notification_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('NotificationService ve Sentry Entegrasyon Testleri (TASK-43)', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      NotificationService.enableMockMode();
    });

    test('NotificationService güvenli şekilde başlatılabilmeli', () async {
      await expectLater(NotificationService.initializeSafely(), completes);
    });

    test('Günlük çalışma hatırlatıcısı başarıyla planlanabilmeli', () async {
      await expectLater(
        NotificationService.scheduleDailyStudyReminder(),
        completes,
      );
    });

    test('Anlık bildirim ve iptal metotları güvenli çalışmalı', () async {
      await expectLater(
        NotificationService.showNotification(
          title: 'Tebrikler!',
          body: 'Günün soru hedefine ulaştın.',
        ),
        completes,
      );

      await expectLater(NotificationService.cancelAll(), completes);
    });

    test(
      'buildSmartSchedule bugün soru çözülmediyse Yanlış Defteri ve seri önceliğini doğru kurar',
      () {
        // 15 Ara 2026 Salı saat 14:00
        final now = DateTime(2026, 12, 15, 14, 0);

        final withMistakes = NotificationService.buildSmartSchedule(
          const SmartReminderContext(
            dailySolvedToday: 0,
            streakDays: 5,
            dueMistakesCount: 4,
          ),
          now: now,
        );
        final dailyMistake = withMistakes.firstWhere(
          (e) => e.id == NotificationService.dailyStudyId,
        );
        expect(dailyMistake.scheduledAt, DateTime(2026, 12, 15, 20, 0));
        expect(dailyMistake.body, contains('4 soru'));

        final withStreakOnly = NotificationService.buildSmartSchedule(
          const SmartReminderContext(
            dailySolvedToday: 0,
            streakDays: 6,
            dueMistakesCount: 0,
          ),
          now: now,
        );
        final dailyStreak = withStreakOnly.firstWhere(
          (e) => e.id == NotificationService.dailyStudyId,
        );
        expect(dailyStreak.scheduledAt, DateTime(2026, 12, 15, 20, 0));
        expect(dailyStreak.title, contains('6 Günlük Serin'));
      },
    );

    test(
      'buildSmartSchedule bugün soru çözüldüyse günlük hatırlatmayı yarına erteler ve 2-5-10 gün win-back + Pazar 11:00 kurar',
      () {
        // 15 Ara 2026 Salı saat 14:00
        final now = DateTime(2026, 12, 15, 14, 0);
        final plan = NotificationService.buildSmartSchedule(
          const SmartReminderContext(
            dailySolvedToday: 10,
            streakDays: 4,
            dueMistakesCount: 3,
            reminderHour: 21,
            reminderMinute: 15,
          ),
          now: now,
        );

        final daily = plan.firstWhere(
          (e) => e.id == NotificationService.dailyStudyId,
        );
        expect(daily.scheduledAt, DateTime(2026, 12, 16, 21, 15));

        final weekly = plan.firstWhere(
          (e) => e.id == NotificationService.weeklyExamId,
        );
        expect(weekly.scheduledAt.weekday, DateTime.sunday);
        expect(weekly.scheduledAt.hour, 11);
        expect(weekly.scheduledAt.minute, 0);

        final day2 = plan.firstWhere(
          (e) => e.id == NotificationService.winBackDay2Id,
        );
        final day5 = plan.firstWhere(
          (e) => e.id == NotificationService.winBackDay5Id,
        );
        final day10 = plan.firstWhere(
          (e) => e.id == NotificationService.winBackDay10Id,
        );
        expect(day2.scheduledAt, DateTime(2026, 12, 17, 19, 30));
        expect(day5.scheduledAt, DateTime(2026, 12, 20, 19, 30));
        expect(day10.scheduledAt, DateTime(2026, 12, 25, 19, 30));
      },
    );

    test(
      'hatırlatma saati ve ilk test sonu öneri bayrağı kalıcı olarak saklanır',
      () async {
        expect(
          await NotificationService.getReminderTime(),
          const TimeOfDay(hour: 20, minute: 0),
        );
        await NotificationService.setReminderTime(
          const TimeOfDay(hour: 19, minute: 30),
        );
        expect(
          await NotificationService.getReminderTime(),
          const TimeOfDay(hour: 19, minute: 30),
        );

        expect(
          await NotificationService.shouldShowPostQuizReminderPrompt(),
          isTrue,
        );
        await NotificationService.markPostQuizReminderPromptShown();
        expect(
          await NotificationService.shouldShowPostQuizReminderPrompt(),
          isFalse,
        );
      },
    );
  });
}
