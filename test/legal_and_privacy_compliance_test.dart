import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sinavist/core/legal/legal_documents.dart';
import 'package:sinavist/features/auth/data/auth_notifier.dart';
import 'package:sinavist/features/profile/presentation/profile_screen.dart';
import 'package:sinavist/shared/widgets/legal_document_viewer_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('TASK-113: LegalDocuments Hukuki Metin ve İletişim Sabitleri', () {
    test('Tüm hukuki başlıklar, e-posta ve sorumluluk reddi metinleri tanımlı olmalı', () {
      expect(LegalDocuments.contactEmail, 'destek@sinavist.com.tr');
      expect(LegalDocuments.privacyPolicyUrl, contains('sinavist.com.tr'));
      expect(LegalDocuments.accountDeletionUrl, contains('sinavist.com.tr'));
      expect(LegalDocuments.shortOsymDisclaimer, contains('bağımsız bir KPSS'));
      expect(LegalDocuments.privacyBody, contains('6698'));
      expect(LegalDocuments.termsBody, contains('ÖSYM'));
    });
  });

  group(
    'TASK-113: LegalDocumentViewerScreen Belge Görüntüleyici Widget Testleri',
    () {
      testWidgets(
        'Gizlilik Politikası ekranı başlık, içerik ve e-posta kutusunu çizer',
        (WidgetTester tester) async {
          await tester.pumpWidget(
            const MaterialApp(
              home: LegalDocumentViewerScreen(
                title: LegalDocuments.privacyTitle,
                content: 'Örnek KVKK Metni İçeriği',
              ),
            ),
          );

          await tester.pumpAndSettle();

          expect(find.text(LegalDocuments.privacyTitle), findsWidgets);
          expect(find.text('Örnek KVKK Metni İçeriği'), findsOneWidget);
          expect(find.textContaining('destek@sinavist.com.tr'), findsOneWidget);
        },
      );
    },
  );

  group('TASK-113: ProfileScreen Hukuk Merkezi ve Hesap Silme Akışı', () {
    testWidgets(
      'ProfileScreen Hukuki & Gizlilik bölümünü ve yasal linkleri içerir',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(800, 2000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          const ProviderScope(
            child: MaterialApp(home: Scaffold(body: ProfileScreen())),
          ),
        );

        await tester.pumpAndSettle();

        // Aşağı kaydırarak Hukuki & Gizlilik bölümüne git
        await tester.scrollUntilVisible(
          find.text('Hukuki & Gizlilik'),
          200,
          scrollable: find.byType(Scrollable).first,
        );

        // Hukuki bölüm başlığı ve öğeleri
        expect(find.text('Hukuki & Gizlilik'), findsOneWidget);
        expect(find.text('Gizlilik Politikası & KVKK'), findsOneWidget);
        expect(find.text('Kullanım Koşulları & Sözleşme'), findsOneWidget);
        expect(find.text('Açık Kaynak Lisansları'), findsOneWidget);
        expect(find.text('Hesabımı ve Verilerimi Sil'), findsOneWidget);

        // Hesap sil butonuna scroll et
        await tester.scrollUntilVisible(
          find.text('Hesabımı ve Verilerimi Sil'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        // Butonu ekran merkezine almak için biraz daha yukarı kaydır
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -250));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Hesabımı ve Verilerimi Sil'));
        await tester.pumpAndSettle();

        expect(find.textContaining('Bu işlem geri alınamaz'), findsOneWidget);
        expect(find.text('Vazgeç'), findsOneWidget);
        expect(find.text('Kalıcı Olarak Sil'), findsOneWidget);

        // Vazgeç'e basınca modal kapanır
        await tester.tap(find.text('Vazgeç'));
        await tester.pumpAndSettle();

        expect(find.textContaining('Bu işlem geri alınamaz'), findsNothing);
      },
    );

    test('AuthNotifier deleteAccountAndData fonksiyonu oturumu ve verileri temizler', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(authProvider.notifier);
      final result = await notifier.deleteAccountAndData();

      expect(result, isTrue);
      expect(container.read(authProvider).isAuthenticated, isFalse);
    });

    test(
      'TASK-164: Bulut silme (RPC) başarılı olursa yerel veriler de silinir',
      () async {
        SharedPreferences.setMockInitialValues({'kalici_anahtar': 'deger'});
        var rpcCalled = false;
        final container = ProviderContainer(
          overrides: [
            accountDeletionRemoteProvider.overrideWithValue(() async {
              rpcCalled = true;
            }),
          ],
        );
        addTearDown(container.dispose);

        final result = await container
            .read(authProvider.notifier)
            .deleteAccountAndData();

        expect(rpcCalled, isTrue);
        expect(result, isTrue);
        expect(container.read(authProvider).errorMessage, isNull);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString('kalici_anahtar'), isNull);
      },
    );

    test('TASK-164: Bulut silme (RPC) hata verirse "silindi" denmez, yerel veri korunur', () async {
      SharedPreferences.setMockInitialValues({'kalici_anahtar': 'deger'});
      final container = ProviderContainer(
        overrides: [
          accountDeletionRemoteProvider.overrideWithValue(() async {
            throw Exception('ağ hatası');
          }),
        ],
      );
      addTearDown(container.dispose);

      final result = await container
          .read(authProvider.notifier)
          .deleteAccountAndData();

      final state = container.read(authProvider);
      expect(result, isFalse);
      expect(state.isLoading, isFalse);
      expect(state.errorMessage, contains('Hesabınız silinemedi'));
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('kalici_anahtar'), 'deger');
    });
  });
}
