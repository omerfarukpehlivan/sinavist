import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sinavist/core/legal/legal_texts.g.dart';
import 'package:sinavist/features/exams/data/models/exam_selection.dart';
import 'package:sinavist/features/profile/data/user_preferences_notifier.dart';
import 'package:sinavist/features/profile/presentation/profile_screen.dart';
import 'package:sinavist/shared/widgets/target_exam_selector_bottom_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
  });

  group('TASK-208: E-KPSS Engel Grubu KVKK m.6 Açık Rıza & Geri Alma', () {
    test('Üretilmiş gizlilik metni KVKK m.6 açık rıza hükmünü içerir', () {
      const fullText = LegalTexts.privacyBody;
      expect(
        fullText.contains(
          'Sağlık verisi gibi özel nitelikli kişisel veri işlemiyoruz.',
        ),
        isFalse,
      );
      expect(fullText.contains('KVKK m.6'), isTrue);
      expect(fullText.contains('E-KPSS engel grubu rızasını geri al'), isTrue);
    });

    testWidgets(
      'E-KPSS seçilince açık rıza kutusu işaretsiz açılır; rıza verilmeden onay düğmesi pasiftir',
      (tester) async {
        tester.view.physicalSize = const Size(430, 932);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final container = ProviderContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(
              home: Scaffold(body: TargetExamSelectorBottomSheet()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Başlangıçta KPSS B Grubu seçili: KVKK kutusu görünmez
        expect(
          find.byKey(const ValueKey('ekpss_kvkk_consent_card')),
          findsNothing,
        );

        // Sınav ailesini E-KPSS yap
        await tester.tap(find.byKey(const ValueKey('picker_family_dropdown')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('picker_family_ekpss')));
        await tester.pumpAndSettle();

        // Açık rıza kartı görünür ve önceden işaretsizdir
        final checkboxFinder = find.byKey(
          const ValueKey('ekpss_kvkk_consent_checkbox'),
        );
        expect(checkboxFinder, findsOneWidget);
        final checkbox = tester.widget<CheckboxListTile>(checkboxFinder);
        expect(checkbox.value, isFalse);

        // Onay düğmesi rıza olmadan pasiftir
        final confirmBtnFinder = find.byKey(
          const ValueKey('exam_selector_confirm_button'),
        );
        final disabledBtn = tester.widget<FilledButton>(confirmBtnFinder);
        expect(disabledBtn.onPressed, isNull);

        // Rıza kutusunu işaretle → onay düğmesi aktifleşir
        await tester.ensureVisible(checkboxFinder);
        await tester.tap(checkboxFinder);
        await tester.pumpAndSettle();

        final enabledBtn = tester.widget<FilledButton>(confirmBtnFinder);
        expect(enabledBtn.onPressed, isNotNull);

        // Onayla → E-KPSS + açık rıza kaydedilir
        await tester.tap(confirmBtnFinder);
        await tester.pumpAndSettle();

        final prefs = container.read(userPreferencesProvider);
        expect(prefs.examSelection.family, KpssExamFamily.ekpss);
        expect(prefs.ekpssHealthDataConsent, isTrue);
        expect(prefs.ekpssHealthDataConsentAt, isNotNull);
      },
    );

    testWidgets(
      'Profil > Hukuki & Gizlilik adımından E-KPSS rızası geri alındığında hedef KPSS B Grubu olur',
      (tester) async {
        tester.view.physicalSize = const Size(430, 1800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final container = ProviderContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(home: Scaffold(body: ProfileScreen())),
          ),
        );
        await tester.pumpAndSettle();

        container
            .read(userPreferencesProvider.notifier)
            .setExamSelection(
              const ExamSelection.ekpss(disabilityGroup: DisabilityGroup.gorme),
              ekpssHealthDataConsent: true,
            );
        await tester.pumpAndSettle();

        final revokeTile = find.byKey(
          const ValueKey('profile_revoke_ekpss_consent_tile'),
        );
        await tester.scrollUntilVisible(
          revokeTile,
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(revokeTile);
        await tester.pumpAndSettle();
        expect(revokeTile, findsOneWidget);

        await tester.tap(revokeTile);
        await tester.pumpAndSettle();

        await tester.tap(find.text('Rızayı Geri Al'));
        await tester.pumpAndSettle();

        final prefs = container.read(userPreferencesProvider);
        expect(prefs.ekpssHealthDataConsent, isFalse);
        expect(prefs.ekpssHealthDataConsentAt, isNull);
        expect(prefs.examSelection.family, KpssExamFamily.bGrubu);
        expect(prefs.examSelection.disabilityGroup, DisabilityGroup.genel);
      },
    );
  });
}
