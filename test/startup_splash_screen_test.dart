import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sinavist/app/theme.dart';
import 'package:sinavist/app/widgets/startup_splash_screen.dart';
import 'package:sinavist/shared/widgets/tugrul_avatar.dart';

void main() {
  group('StartupSplashScreen ve KadroAppBootstrap Testleri', () {
    testWidgets(
      'Açılış yükleme ekranında maskotlar sırayla değişir ve progress gösterilir',
      (tester) async {
        const sequence = [
          TugrulMood.coach,
          TugrulMood.history,
          TugrulMood.victory,
        ];

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: const StartupSplashScreen(
              progress: 0.45,
              statusText: 'Çalışma profili yükleniyor...',
              cycleInterval: Duration(milliseconds: 300),
              moods: sequence,
            ),
          ),
        );

        expect(find.byType(LinearProgressIndicator), findsOneWidget);
        expect(find.text('Çalışma profili yükleniyor...'), findsOneWidget);
        expect(
          tester.widget<TugrulAvatar>(find.byType(TugrulAvatar)).mood,
          TugrulMood.coach,
        );

        await tester.pump(const Duration(milliseconds: 305));
        await tester.pump(const Duration(milliseconds: 260));
        await tester.pump();
        expect(
          find.byKey(const ValueKey<TugrulMood>(TugrulMood.history)),
          findsOneWidget,
        );

        await tester.pump(const Duration(milliseconds: 305));
        await tester.pump(const Duration(milliseconds: 260));
        await tester.pump();
        expect(
          find.byKey(const ValueKey<TugrulMood>(TugrulMood.victory)),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Senkron ekranı: belirsiz çubuk, metinler ve sistem açılışıyla aynı koyu zemin',
      (WidgetTester tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: const StartupSplashScreen(
              progress: 0,
              indeterminate: true,
              statusText: 'Verileriniz senkronize ediliyor...',
              detailText:
                  'Günlük çalışma planınız ve ilerlemeniz hazırlanıyor.',
              cycleInterval: Duration(milliseconds: 300),
            ),
          ),
        );
        // İlk maskot, sistem açılış ekranındaki Tuğrul ile aynıdır.
        expect(
          tester.widget<TugrulAvatar>(find.byType(TugrulAvatar)).mood,
          TugrulMood.coach,
        );
        await tester.pump(const Duration(milliseconds: 400));

        expect(find.text('Verileriniz senkronize ediliyor...'), findsOneWidget);
        expect(
          find.text('Günlük çalışma planınız ve ilerlemeniz hazırlanıyor.'),
          findsOneWidget,
        );
        expect(
          tester
              .widget<LinearProgressIndicator>(
                find.byType(LinearProgressIndicator),
              )
              .value,
          isNull,
        );
        final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
        expect(scaffold.backgroundColor, AppTheme.splashBackground);
      },
    );

    testWidgets(
      'StartupSplashScreen açık/koyu temada telefon ve tablette taşmasız çizilir',
      (tester) async {
        for (final size in const [Size(360, 640), Size(1280, 800)]) {
          for (final theme in [AppTheme.light, AppTheme.dark]) {
            tester.view.physicalSize = size;
            tester.view.devicePixelRatio = 1.0;

            await tester.pumpWidget(
              MaterialApp(
                theme: theme,
                home: const StartupSplashScreen(
                  progress: 0.65,
                  statusText: 'Soru havuzu hazırlanıyor...',
                ),
              ),
            );
            await tester.pump(const Duration(milliseconds: 100));

            expect(find.text('Sınavist'), findsOneWidget);
            expect(tester.takeException(), isNull);
          }
        }

        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      },
    );

    testWidgets('KadroAppBootstrap yükleme bitince ana uygulamaya geçer', (
      tester,
    ) async {
      final gate = Completer<List<dynamic>>();

      await tester.pumpWidget(
        KadroAppBootstrap(
          minSplashDuration: Duration.zero,
          mascotCycleInterval: const Duration(milliseconds: 200),
          bootstrapLoader: ({required onProgress}) {
            onProgress(0.4, 'Veriler yükleniyor...');
            return gate.future;
          },
          appBuilder: (_) => const MaterialApp(
            home: Scaffold(body: Center(child: Text('Ana Uygulama Hazır'))),
          ),
        ),
      );

      expect(find.byType(StartupSplashScreen), findsOneWidget);
      expect(find.text('Veriler yükleniyor...'), findsOneWidget);

      gate.complete(const []);
      await tester.pumpAndSettle();

      expect(find.byType(StartupSplashScreen), findsNothing);
      expect(find.text('Ana Uygulama Hazır'), findsOneWidget);
    });
  });
}
