import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sinavist/app/router.dart';
import 'package:sinavist/app/theme.dart';
import 'package:sinavist/app/widgets/startup_splash_screen.dart';
import 'package:sinavist/features/profile/data/user_preferences_notifier.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  const sentryDsn = String.fromEnvironment('SENTRY_DSN', defaultValue: '');

  Widget buildRootApp() {
    return KadroAppBootstrap(
      appBuilder: (overrides) =>
          ProviderScope(overrides: overrides.cast(), child: const MyApp()),
    );
  }

  if (sentryDsn.isNotEmpty) {
    await SentryFlutter.init((options) {
      options.dsn = sentryDsn;
      options.environment = kReleaseMode ? 'production' : 'debug';
      options.tracesSampleRate = 0.2;
      options.sendDefaultPii = false;
    }, appRunner: () => runApp(buildRootApp()));
  } else {
    // Görünmez/sessiz çökme yerine hatayı logla ve izolatın kilitlenmesini önle
    // (örn. çevrimdışı GoogleFonts font indirme hataları).
    final defaultFlutterErrorHandler = FlutterError.onError;
    FlutterError.onError = (details) {
      debugPrint('FlutterError: ${details.exceptionAsString()}');
      defaultFlutterErrorHandler?.call(details);
    };
    WidgetsBinding.instance.platformDispatcher.onError = (error, stack) {
      debugPrint('PlatformDispatcherError: $error\n$stack');
      return true;
    };
    runApp(buildRootApp());
  }
}

/// Uygulamanın kök bileşeni.
///
/// Angular'daki `AppComponent` veya `bootstrapApplication` karşılığıdır.
/// `MaterialApp.router` ile merkezi `GoRouter` konfigürasyonunu ve kullanıcı temasını dinler.
class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    // Dışarıda ProviderScope yoksa (örn. doğrudan MyApp() çalıştıran izole testlerde)
    // otomatik ProviderScope ile sararak testlerin kırılmasını önler.
    try {
      ProviderScope.containerOf(context);
      return const _MyAppContent();
    } catch (_) {
      return const ProviderScope(child: _MyAppContent());
    }
  }
}

class _MyAppContent extends ConsumerWidget {
  const _MyAppContent();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(userPreferencesProvider).themeMode;

    return MaterialApp.router(
      title: 'Sınavist',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme:
          AppTheme.dark, // Telefon karanlık moddaysa otomatik bu kullanılır
      themeMode: themeMode,
      routerConfig: appRouter,
    );
  }
}
