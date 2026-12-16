import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

/// Akıllı yerel bildirim planlaması için kullanıcının güncel çalışma özeti.
class SmartReminderContext {
  final int dailySolvedToday;
  final int streakDays;
  final int dueMistakesCount;
  final int reminderHour;
  final int reminderMinute;

  const SmartReminderContext({
    this.dailySolvedToday = 0,
    this.streakDays = 0,
    this.dueMistakesCount = 0,
    this.reminderHour = NotificationService.defaultReminderHour,
    this.reminderMinute = NotificationService.defaultReminderMinute,
  });

  SmartReminderContext copyWith({
    int? dailySolvedToday,
    int? streakDays,
    int? dueMistakesCount,
    int? reminderHour,
    int? reminderMinute,
  }) {
    return SmartReminderContext(
      dailySolvedToday: dailySolvedToday ?? this.dailySolvedToday,
      streakDays: streakDays ?? this.streakDays,
      dueMistakesCount: dueMistakesCount ?? this.dueMistakesCount,
      reminderHour: reminderHour ?? this.reminderHour,
      reminderMinute: reminderMinute ?? this.reminderMinute,
    );
  }
}

/// Planlanan tekil bir yerel bildirimin test edilebilir veri modeli.
class ScheduledReminderItem {
  final int id;
  final String channelId;
  final String channelName;
  final String channelDescription;
  final String title;
  final String body;
  final DateTime scheduledAt;
  final DateTimeComponents? matchDateTimeComponents;

  const ScheduledReminderItem({
    required this.id,
    required this.channelId,
    required this.channelName,
    required this.channelDescription,
    required this.title,
    required this.body,
    required this.scheduledAt,
    this.matchDateTimeComponents,
  });
}

/// KPSS Günlük Çalışma, Akıllı Geri Dönüş (Retention) ve Haftalık Deneme Bildirim Servisi.
///
/// - Günlük çalışma hatırlatması kullanıcının seçtiği saatte (varsayılan 20:00)
///   planlanır; kullanıcı o gün zaten soru çözdüyse yarına ertelenir.
/// - Geri dönüş (win-back) bildirimleri 2., 5. ve 10. günde (19:30) planlanır;
///   uygulama her açıldığında sıfırlanır, 10. günden sonra spam yapmaz.
/// - Haftalık deneme hatırlatması Pazar 11:00'e sabitlenir.
/// - Bildirim izni soğuk açılışta istenmez; Profil anahtarı veya ilk test sonu
///   tek seferlik öneri kartı üzerinden kullanıcı onayıyla istenir (TASK-164).
class NotificationService {
  static final FlutterLocalNotificationsPlugin _notificationsPlugin =
      FlutterLocalNotificationsPlugin();

  static bool _isInitialized = false;
  static bool _mockMode = false;
  static bool _timeZoneReady = false;

  /// Varsayılan günlük hatırlatma saati (20:00).
  static const int defaultReminderHour = 20;
  static const int defaultReminderMinute = 0;

  /// Bildirim ID'leri (iptal/güncelleme için sabit).
  static const int dailyStudyId = 1001;
  static const int weeklyExamId = 1002;
  static const int streakProtectionId = 1003;
  static const int winBackDay2Id = 1011;
  static const int winBackDay5Id = 1012;
  static const int winBackDay10Id = 1013;

  static const List<int> _managedSmartIds = [
    dailyStudyId,
    weeklyExamId,
    winBackDay2Id,
    winBackDay5Id,
    winBackDay10Id,
  ];

  /// Hatırlatıcı tercihinin `SharedPreferences` anahtarı.
  @visibleForTesting
  static const String reminderPrefKey = 'notifications_daily_reminder_enabled';

  @visibleForTesting
  static const String reminderHourPrefKey = 'notifications_reminder_hour';

  @visibleForTesting
  static const String reminderMinutePrefKey = 'notifications_reminder_minute';

  @visibleForTesting
  static const String postQuizPromptShownKey =
      'notifications_post_quiz_prompt_shown';

  static bool get _isMobileDevice =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  /// Test senaryolarında mock modunu etkinleştirir.
  static void enableMockMode() {
    _mockMode = true;
  }

  @visibleForTesting
  static void resetForTest() {
    _mockMode = false;
    _isInitialized = false;
  }

  static void _ensureTimeZoneInitialized() {
    if (_timeZoneReady) return;
    try {
      tz_data.initializeTimeZones();
      final offset = DateTime.now().timeZoneOffset;
      tz.Location? matched;
      if (offset == const Duration(hours: 3)) {
        try {
          matched = tz.getLocation('Europe/Istanbul');
        } catch (_) {}
      }
      if (matched == null) {
        final nowUtcMs = DateTime.now().toUtc().millisecondsSinceEpoch;
        for (final location in tz.timeZoneDatabase.locations.values) {
          if (location.timeZone(nowUtcMs).offset == offset) {
            matched = location;
            break;
          }
        }
      }
      tz.setLocalLocation(matched ?? tz.UTC);
      _timeZoneReady = true;
    } catch (e) {
      debugPrint('TimeZone init hatası: $e');
    }
  }

  /// Kullanıcının güncel durumuna göre tüm akıllı bildirim planını hesaplar (saf fonksiyon).
  static List<ScheduledReminderItem> buildSmartSchedule(
    SmartReminderContext context, {
    DateTime? now,
  }) {
    final reference = now ?? DateTime.now();
    final hour = context.reminderHour.clamp(0, 23);
    final minute = context.reminderMinute.clamp(0, 59);

    // 1. Günlük çalışma hatırlatması (bugün çözüldüyse veya saat geçtiyse yarına kaydır)
    final todayTarget = DateTime(
      reference.year,
      reference.month,
      reference.day,
      hour,
      minute,
    );
    final scheduleForTomorrow =
        context.dailySolvedToday > 0 || !todayTarget.isAfter(reference);
    final dailyTime = scheduleForTomorrow
        ? todayTarget.add(const Duration(days: 1))
        : todayTarget;

    final String dailyTitle;
    final String dailyBody;
    if (!scheduleForTomorrow && context.dueMistakesCount > 0) {
      dailyTitle = 'Yanlış Defteriniz Sizi Bekliyor';
      dailyBody =
          'Bugün tekrar etmeniz gereken ${context.dueMistakesCount} soru birikti. 5 dakikada tazeleyelim mi?';
    } else if (!scheduleForTomorrow && context.streakDays >= 2) {
      dailyTitle = '${context.streakDays} Günlük Seriniz Kırılmak Üzere';
      dailyBody =
          'Günü kapatmadan birkaç soru çözerek ${context.streakDays} günlük çalışma serinizi koruyun.';
    } else {
      dailyTitle = 'Sınavist · Günlük Planınız Hazır';
      dailyBody =
          '10 dakikalık kısa bir testle KPSS çalışma ritminizi koruyabilirsiniz.';
    }

    // 2. Haftalık Pazar 11:00 deneme hatırlatması
    final daysUntilSunday = (DateTime.sunday - reference.weekday) % 7;
    var nextSunday = DateTime(
      reference.year,
      reference.month,
      reference.day + daysUntilSunday,
      11,
      0,
    );
    if (!nextSunday.isAfter(reference)) {
      nextSunday = nextSunday.add(const Duration(days: 7));
    }

    // 3. Geri dönüş (Win-back) basamakları: +2, +5, +10 gün saat 19:30
    DateTime winBackAt(int daysAhead) => DateTime(
      reference.year,
      reference.month,
      reference.day + daysAhead,
      19,
      30,
    );

    return [
      ScheduledReminderItem(
        id: dailyStudyId,
        channelId: 'daily_study_channel',
        channelName: 'Günlük Çalışma Hatırlatıcı',
        channelDescription:
            'KPSS günlük soru hedefi, yanlış defteri ve seri hatırlatıcıları',
        title: dailyTitle,
        body: dailyBody,
        scheduledAt: dailyTime,
      ),
      ScheduledReminderItem(
        id: weeklyExamId,
        channelId: 'weekly_exam_channel',
        channelName: 'Haftalık Deneme Hatırlatıcı',
        channelDescription: 'Pazar günü KPSS deneme sınavı hatırlatmaları',
        title: 'Pazar Deneme Vakti',
        body: 'Bu haftaki netinizi görmek için bir KPSS denemesi çözün.',
        scheduledAt: nextSunday,
        matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
      ),
      ScheduledReminderItem(
        id: winBackDay2Id,
        channelId: 'retention_winback_channel',
        channelName: 'Çalışma Ritmi Hatırlatmaları',
        channelDescription:
            'Birkaç gün ara verildiğinde nazik geri dönüş hatırlatmaları',
        title: 'Ritmi Yeniden Yakalayalım',
        body:
            '2 gündür ara verdiniz. 5 soruluk hızlı bir tekrarla kaldığınız yerden devam edin.',
        scheduledAt: winBackAt(2),
      ),
      ScheduledReminderItem(
        id: winBackDay5Id,
        channelId: 'retention_winback_channel',
        channelName: 'Çalışma Ritmi Hatırlatmaları',
        channelDescription:
            'Birkaç gün ara verildiğinde nazik geri dönüş hatırlatmaları',
        title: 'Kısa Bir Tekrar Çok Şey Değiştirir',
        body:
            'KPSS\'de en çok neti düzenli tekrar kazandırır. 3 dakikalık bilgi kartlarıyla dönmeye ne dersiniz?',
        scheduledAt: winBackAt(5),
      ),
      ScheduledReminderItem(
        id: winBackDay10Id,
        channelId: 'retention_winback_channel',
        channelName: 'Çalışma Ritmi Hatırlatmaları',
        channelDescription:
            'Birkaç gün ara verildiğinde nazik geri dönüş hatırlatmaları',
        title: 'Sınavist Sizi Bekliyor',
        body:
            'Yeni günlük planınız hazır. Dilediğiniz zaman kaldığınız yerden devam edebilirsiniz.',
        scheduledAt: winBackAt(10),
      ),
    ];
  }

  /// Bildirim eklentisini güvenli şekilde başlatır (izin istemeden).
  ///
  /// Kullanıcı hatırlatıcıyı daha önce açtıysa planlamalar yenilenir.
  static Future<void> initializeSafely() async {
    if (_mockMode) return;
    try {
      if (!_isMobileDevice) {
        _isInitialized = false;
        return;
      }

      _ensureTimeZoneInitialized();

      const AndroidInitializationSettings androidSettings =
          AndroidInitializationSettings('@drawable/ic_stat_notification');

      // İzin burada istenmez; `enableDailyReminders` çağrılınca istenir.
      const DarwinInitializationSettings iosSettings =
          DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          );

      const InitializationSettings initSettings = InitializationSettings(
        android: androidSettings,
        iOS: iosSettings,
      );

      await _notificationsPlugin
          .initialize(settings: initSettings)
          .timeout(const Duration(seconds: 4));
      _isInitialized = true;

      if (await isDailyReminderEnabled()) {
        await syncSmartReminders(const SmartReminderContext()).timeout(
          const Duration(seconds: 4),
        );
      }
    } catch (e) {
      debugPrint(
        'NotificationService initialize hatası (Mock moda geçiliyor): $e',
      );
      _isInitialized = false;
    }
  }

  /// Kullanıcının hatırlatıcıyı açıp açmadığını döner.
  static Future<bool> isDailyReminderEnabled() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(reminderPrefKey) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Kullanıcının seçtiği günlük hatırlatma saatini döner (varsayılan 20:00).
  static Future<TimeOfDay> getReminderTime() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final hour = (prefs.getInt(reminderHourPrefKey) ?? defaultReminderHour)
          .clamp(0, 23);
      final minute =
          (prefs.getInt(reminderMinutePrefKey) ?? defaultReminderMinute).clamp(
            0,
            59,
          );
      return TimeOfDay(hour: hour, minute: minute);
    } catch (_) {
      return const TimeOfDay(
        hour: defaultReminderHour,
        minute: defaultReminderMinute,
      );
    }
  }

  /// Günlük hatırlatma saatini kaydeder; hatırlatıcılar açıksa planı yeniler.
  static Future<void> setReminderTime(
    TimeOfDay time, {
    SmartReminderContext? context,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(reminderHourPrefKey, time.hour);
      await prefs.setInt(reminderMinutePrefKey, time.minute);
    } catch (e) {
      debugPrint('Hatırlatma saati kaydedilemedi: $e');
    }

    if (await isDailyReminderEnabled()) {
      final base = context ?? const SmartReminderContext();
      await syncSmartReminders(
        base.copyWith(reminderHour: time.hour, reminderMinute: time.minute),
      );
    }
  }

  /// İlk test sonrası tek seferlik hatırlatma öneri kartının gösterilip
  /// gösterilmeyeceğini döner.
  static Future<bool> shouldShowPostQuizReminderPrompt() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final enabled = prefs.getBool(reminderPrefKey) ?? false;
      final alreadyShown = prefs.getBool(postQuizPromptShownKey) ?? false;
      return !enabled && !alreadyShown;
    } catch (_) {
      return false;
    }
  }

  /// İlk test sonrası öneri kartının görüldüğünü/kapatıldığını kaydeder.
  static Future<void> markPostQuizReminderPromptShown() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(postQuizPromptShownKey, true);
    } catch (_) {}
  }

  /// Bildirim iznini ister; izin verilirse akıllı hatırlatıcıları planlar.
  ///
  /// İzin reddedilirse tercih kapalı kalır ve `false` döner.
  static Future<bool> enableDailyReminders({
    SmartReminderContext? context,
  }) async {
    final granted = await _requestPermission();
    if (!granted) {
      await _saveReminderPreference(false);
      return false;
    }
    await _saveReminderPreference(true);
    await markPostQuizReminderPromptShown();
    await syncSmartReminders(context ?? const SmartReminderContext());
    return true;
  }

  /// Hatırlatıcıları kapatır ve planlanmış tüm bildirimleri iptal eder.
  static Future<void> disableDailyReminders() async {
    await _saveReminderPreference(false);
    await cancelAll();
  }

  /// Akıllı bildirim planını güncel çalışma durumuna göre baştan kurar.
  ///
  /// Hatırlatıcılar kapalıysa hiçbir şey planlamaz.
  static Future<void> syncSmartReminders(SmartReminderContext context) async {
    if (!await isDailyReminderEnabled()) return;
    if (_mockMode || !_isInitialized) return;

    _ensureTimeZoneInitialized();
    final savedTime = await getReminderTime();
    final effectiveContext = context.copyWith(
      reminderHour: savedTime.hour,
      reminderMinute: savedTime.minute,
    );
    final plan = buildSmartSchedule(effectiveContext);

    for (final id in _managedSmartIds) {
      try {
        await _notificationsPlugin.cancel(id: id);
      } catch (_) {}
    }

    for (final item in plan) {
      await _scheduleItem(item);
    }
  }

  static Future<void> _scheduleItem(ScheduledReminderItem item) async {
    try {
      final androidDetails = AndroidNotificationDetails(
        item.channelId,
        item.channelName,
        channelDescription: item.channelDescription,
        importance: Importance.high,
        priority: Priority.high,
      );
      final platformDetails = NotificationDetails(
        android: androidDetails,
        iOS: const DarwinNotificationDetails(),
      );
      final tzTime = tz.TZDateTime.from(item.scheduledAt, tz.local);

      await _notificationsPlugin.zonedSchedule(
        id: item.id,
        title: item.title,
        body: item.body,
        scheduledDate: tzTime,
        notificationDetails: platformDetails,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: item.matchDateTimeComponents,
      );
    } catch (e) {
      debugPrint('zonedSchedule hatası (${item.id}): $e');
    }
  }

  static Future<void> _saveReminderPreference(bool enabled) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(reminderPrefKey, enabled);
    } catch (e) {
      debugPrint('Hatırlatıcı tercihi kaydedilemedi: $e');
    }
  }

  /// Platformun bildirim iznini ister (Android 13+ ve iOS).
  static Future<bool> _requestPermission() async {
    if (_mockMode) return true;
    if (!_isMobileDevice || !_isInitialized) return false;
    try {
      if (Platform.isAndroid) {
        final android = _notificationsPlugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >();
        // Android 12 ve öncesinde izin gerekmez; eklenti `true` döner.
        return await android?.requestNotificationsPermission() ?? false;
      }
      final ios = _notificationsPlugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >();
      return await ios?.requestPermissions(
            alert: true,
            badge: true,
            sound: true,
          ) ??
          false;
    } catch (e) {
      debugPrint('Bildirim izni istenemedi: $e');
      return false;
    }
  }

  /// Günlük akşam çalışma ve seri koruma hatırlatıcısını planlar.
  static Future<void> scheduleDailyStudyReminder() async {
    if (_mockMode || !_isInitialized) return;
    _ensureTimeZoneInitialized();
    final savedTime = await getReminderTime();
    final plan = buildSmartSchedule(
      SmartReminderContext(
        reminderHour: savedTime.hour,
        reminderMinute: savedTime.minute,
      ),
    );
    await _scheduleItem(plan.firstWhere((e) => e.id == dailyStudyId));
  }

  /// Anlık test veya tebrik bildirimi gösterir.
  static Future<void> showNotification({
    required String title,
    required String body,
    int id = 0,
  }) async {
    if (_mockMode || !_isInitialized) {
      debugPrint('[Mock Notification] $title: $body');
      return;
    }

    try {
      const AndroidNotificationDetails androidDetails =
          AndroidNotificationDetails(
            'instant_alerts_channel',
            'Anlık Bildirimler',
            channelDescription: 'Ödül ve başarım bildirimleri',
            importance: Importance.max,
            priority: Priority.high,
          );

      const NotificationDetails platformDetails = NotificationDetails(
        android: androidDetails,
        iOS: DarwinNotificationDetails(),
      );

      await _notificationsPlugin.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: platformDetails,
      );
    } catch (e) {
      debugPrint('showNotification hatası: $e');
    }
  }

  /// Pazar 11:00 haftalık KPSS deneme hatırlatıcısını planlar (TASK-97).
  static Future<void> scheduleWeeklyExamReminder() async {
    if (_mockMode || !_isInitialized) return;
    _ensureTimeZoneInitialized();
    final plan = buildSmartSchedule(const SmartReminderContext());
    await _scheduleItem(plan.firstWhere((e) => e.id == weeklyExamId));
  }

  /// Kullanıcının çalışma serisi (streak) tehlikeye girdiğinde anlık hatırlatma gönderir (TASK-97).
  static Future<void> triggerStreakProtectionAlert(int streakDays) async {
    await showNotification(
      id: streakProtectionId,
      title: '$streakDays günlük serinizi koruyun',
      body:
          'Günü kapatmadan birkaç soru çözerek çalışma serinizi sürdürebilirsiniz.',
    );
  }

  /// Planlanan tüm bildirimleri iptal eder.
  static Future<void> cancelAll() async {
    if (_mockMode || !_isInitialized) return;
    try {
      await _notificationsPlugin.cancelAll();
    } catch (e) {
      debugPrint('cancelAll hatası: $e');
    }
  }
}
