// Karşılaştırma yardımcısı: Flutter açılış ekranının ilk karesini iPhone 18 Pro
// boyutunda (402x874 pt, 3x) PNG'ye yazar. Sistem açılış ekranı ekran
// görüntüsüyle konum/boyut karşılaştırması için kullanılır.
//   flutter test tools/splash/render_flutter_splash_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sinavist/app/widgets/startup_splash_screen.dart';
import 'package:sinavist/shared/widgets/tugrul_avatar.dart';

void main() {
  testWidgets('Flutter açılış ekranı ilk kare', (tester) async {
    tester.view.physicalSize = const Size(1206, 2622);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: const MaterialApp(
          debugShowCheckedModeBanner: false,
          home: StartupSplashScreen(
            progress: 0.12,
            statusText: 'Sınavist hazırlanıyor...',
          ),
        ),
      ),
    );
    await tester.runAsync(() async {
      await precacheImage(
        AssetImage(TugrulMood.coach.assetPath),
        tester.element(find.byType(TugrulAvatar)),
      );
    });
    await tester.pump(const Duration(milliseconds: 50));
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final bytes = await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 3.0);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      return data!.buffer.asUint8List();
    });
    File('/private/tmp/claude-501/s/379330061144/scratchpad/flutter_splash_first_frame.png')
        .writeAsBytesSync(bytes!);
  });
}
