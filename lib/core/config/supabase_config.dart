import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Supabase proje bağlantı yapılandırması.
class SupabaseConfig {
  SupabaseConfig._();

  static const String url = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://axfxciyuvcdbavhzsfwu.supabase.co',
  );

  static const String anonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImF4ZnhjaXl1dmNkYmF2aHpzZnd1Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTM1NjU4NTcsImV4cCI6MjEwOTE0MTg1N30.irV-ZOP2Ii1Y8k0ksC-KOF7D811avX6GXRbsxvMC78M',
  );

  static bool _initialized = false;

  /// Supabase arka planda hazır olduğunda dinleyicileri (ör. `topicLessonUnitsProvider`)
  /// uyarmak için kullanılan bildirimci.
  static final ValueNotifier<bool> readyNotifier = ValueNotifier<bool>(false);

  static bool get _isFlutterTest =>
      !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

  /// Test ortamında (`FLUTTER_TEST`) çalışılıp çalışılmadığını döner.
  ///
  /// Web/Angular karşılığı: `environment.isTest` bayrağı.
  static bool get isFlutterTest => _isFlutterTest;

  /// URL ve Anon Key tanımlıysa ve Supabase başarıyla başlatıldıysa true döner.
  static bool get isReady =>
      !_isFlutterTest && _initialized && url.isNotEmpty && anonKey.isNotEmpty;

  /// Süren (veya biten) tek başlatma işi. `Supabase.initialize` ikinci kez
  /// çağrılamaz; bu yüzden zaman aşımından sonra da aynı iş beklenir.
  static Future<void>? _initFuture;

  /// Uygulama açılışında (`main.dart`) güvenli şekilde Supabase'i başlatır.
  ///
  /// Açılışı en fazla 4 sn bekletir; süre dolarsa uygulama yerel modda açılmaya
  /// devam eder. Ancak başlatma arka planda bittiğinde [isReady] kendiliğinden
  /// `true` olur; böylece yavaş cihazda bulut özellikleri kalıcı olarak kapanmaz.
  ///
  /// Angular/Web Karşılığı: `APP_INITIALIZER` zaman aşımına uğrasa da servisin
  /// arka planda hazır olunca kendini "ready" işaretlemesi.
  static Future<void> initializeSafely() async {
    if (_isFlutterTest || url.isEmpty || anonKey.isEmpty || _initialized) {
      return;
    }
    _initFuture ??= _startInitialization();
    try {
      await _initFuture!.timeout(const Duration(seconds: 4));
    } catch (_) {
      // Zaman aşımı: başlatma sürüyor, bitince bayrak kendisi açılır.
    }
  }

  static Future<void> _startInitialization() async {
    try {
      await Supabase.initialize(url: url, publishableKey: anonKey);
      _initialized = true;
      readyNotifier.value = true;
    } catch (e) {
      debugPrint('[SupabaseConfig] Başlatma başarısız, yerel modda: $e');
      _initFuture = null; // Sonraki çağrıda yeniden denenebilsin.
    }
  }

  /// Güvenli SupabaseClient erişimi (hazır değilse null döner).
  static SupabaseClient? get clientOrNull =>
      isReady ? Supabase.instance.client : null;
}
