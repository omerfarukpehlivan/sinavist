import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// KPSS Günlük Çalışma ve Seri Hatırlatıcı Bildirim Servisi.
///
/// Akşam saat 20:00'de veya günlük çalışma saatlerinde kullanıcıya
/// motivasyonel bildirim gönderir.
/// Test ortamında otomatik olarak sessiz mock moduna geçer.
///
/// Bildirim izni soğuk açılışta istenmez; kullanıcı Profil > "Günlük
/// hatırlatma" anahtarını açtığında istenir (Android 13+ `POST_NOTIFICATIONS`,
/// iOS bildirim izni — TASK-164). Tercih cihaza özeldir, buluta yazılmaz.
class NotificationService {
  static final FlutterLocalNotificationsPlugin _notificationsPlugin =
      FlutterLocalNotificationsPlugin();

  static bool _isInitialized = false;
  static bool _mockMode = false;

  /// Hatırlatıcı tercihinin `SharedPreferences` anahtarı.
  @visibleForTesting
  static const String reminderPrefKey = 'notifications_daily_reminder_enabled';

  static bool get _isMobileDevice =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  /// Test senaryolarında mock modunu etkinleştirir.
  static void enableMockMode() {
    _mockMode = true;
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
        await _scheduleReminders().timeout(const Duration(seconds: 4));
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

  /// Bildirim iznini ister; izin verilirse hatırlatıcıları planlar.
  ///
  /// İzin reddedilirse tercih kapalı kalır ve `false` döner.
  static Future<bool> enableDailyReminders() async {
    final granted = await _requestPermission();
    if (!granted) {
      await _saveReminderPreference(false);
      return false;
    }
    await _saveReminderPreference(true);
    await _scheduleReminders();
    return true;
  }

  /// Hatırlatıcıları kapatır ve planlanmış bildirimleri iptal eder.
  static Future<void> disableDailyReminders() async {
    await _saveReminderPreference(false);
    await cancelAll();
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

  static Future<void> _scheduleReminders() async {
    await Future.wait([
      scheduleDailyStudyReminder(),
      scheduleWeeklyExamReminder(),
    ]);
  }

  /// Günlük akşam çalışma ve seri koruma hatırlatıcısını planlar.
  static Future<void> scheduleDailyStudyReminder() async {
    if (_mockMode || !_isInitialized) return;

    try {
      const AndroidNotificationDetails androidDetails =
          AndroidNotificationDetails(
            'daily_study_channel',
            'Günlük Çalışma Hatırlatıcı',
            channelDescription:
                'KPSS günlük soru hedefi ve seri hatırlatıcı bildirimler',
            importance: Importance.high,
            priority: Priority.high,
          );

      const NotificationDetails platformDetails = NotificationDetails(
        android: androidDetails,
        iOS: DarwinNotificationDetails(),
      );

      // Her gün tekrarlanan bildirim
      await _notificationsPlugin.periodicallyShow(
        id: 1001,
        title: 'Sınavist',
        body: 'Bugünkü serinizi korumak ve günlük hedefinizi tamamlamak için birkaç soru çözebilirsiniz.',
        repeatInterval: RepeatInterval.daily,
        notificationDetails: platformDetails,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    } catch (e) {
      debugPrint('scheduleDailyStudyReminder hatası: $e');
    }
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

  /// Pazar günleri haftalık 60 soruluk Genel Kültür Denemesi hatırlatıcısı planlar (TASK-97).
  static Future<void> scheduleWeeklyExamReminder() async {
    if (_mockMode || !_isInitialized) return;

    try {
      const AndroidNotificationDetails androidDetails =
          AndroidNotificationDetails(
            'weekly_exam_channel',
            'Haftalık Deneme Hatırlatıcı',
            channelDescription: 'Pazar günü KPSS deneme sınavı hatırlatmaları',
            importance: Importance.high,
            priority: Priority.high,
          );

      const NotificationDetails platformDetails = NotificationDetails(
        android: androidDetails,
        iOS: DarwinNotificationDetails(),
      );

      await _notificationsPlugin.periodicallyShow(
        id: 1002,
        title: 'Haftalık KPSS Deneme Vakti',
        body: 'Bugün bir KPSS denemesi çözerek netlerinizi kontrol edebilirsiniz.',
        repeatInterval: RepeatInterval.weekly,
        notificationDetails: platformDetails,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    } catch (e) {
      debugPrint('scheduleWeeklyExamReminder hatası: $e');
    }
  }

  /// Kullanıcının çalışma serisi (streak) tehlikeye girdiğinde anlık hatırlatma gönderir (TASK-97).
  static Future<void> triggerStreakProtectionAlert(int streakDays) async {
    await showNotification(
      id: 1003,
      title: '$streakDays günlük serinizi koruyun',
      body: 'Günü kapatmadan birkaç soru çözerek çalışma serinizi sürdürebilirsiniz.',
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
