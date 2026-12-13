// Sistem açılış (flutter_native_splash) görselini, uygulamadaki açılış
// ekranının İLK karesiyle birebir aynı üretir: TugrulAvatar(coach, 112dp,
// halka 3dp) şeffaf 288x288dp tuvalde, 4x yoğunlukla (1152 px).
//
// Çalıştırma (test klasörü dışında olduğu için normal `flutter test` koşmaz):
//   flutter test tools/splash/generate_splash_avatar_test.dart
// Sonra: dart run flutter_native_splash:create
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sinavist/app/theme.dart';
import 'package:sinavist/shared/widgets/tugrul_avatar.dart';

void main() {
  testWidgets('Açılış maskotu PNG üret', (tester) async {
    tester.view.physicalSize = const Size(1152, 1152);
    tester.view.devicePixelRatio = 4.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final key = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          backgroundColor: Colors.transparent,
          body: RepaintBoundary(
            key: key,
            child: const SizedBox(
              width: 288,
              height: 288,
              child: Center(
                child: TugrulAvatar(
                  mood: TugrulMood.coach,
                  size: 112,
                  ringWidth: 3,
                ),
              ),
            ),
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
    await tester.pumpAndSettle();

    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final bytes = await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 4.0);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      return data!.buffer.asUint8List();
    });
    File('design-system/kadro/source/splash_avatar_1152.png')
        .writeAsBytesSync(bytes!);
  });
}
