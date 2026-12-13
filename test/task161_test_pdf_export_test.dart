import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sinavist/app/theme.dart';
import 'package:sinavist/core/services/pdf/test_pdf_export_service.dart';
import 'package:sinavist/core/widgets/test_pdf_export_sheet.dart';
import 'package:sinavist/features/mistakes/data/mistake_repository.dart';
import 'package:sinavist/features/mistakes/presentation/mistakes_screen.dart';
import 'package:sinavist/features/profile/presentation/paywall_screen.dart';
import 'package:sinavist/features/quiz/data/models/question.dart';
import 'package:sinavist/features/quiz/data/models/quiz_result.dart';
import 'package:sinavist/features/quiz/presentation/quiz_result_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _sampleFigureSvg =
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 120 80" width="120" height="80" fill="none" stroke="currentColor">'
    '<polygon points="10,70 110,70 60,15" stroke-width="2"/>'
    '<text x="60" y="55" fill="currentColor" text-anchor="middle" font-size="10">ABC</text>'
    '</svg>';

List<Question> _buildSampleQuestions(int count) {
  return List<Question>.generate(count, (i) {
    final n = i + 1;
    return Question(
      id: 'pdf-q-$n',
      lesson: n.isEven ? 'Matematik & Geometri' : 'Tarih',
      topic: n.isEven
          ? 'Üslü ve Köklü İfadeler'
          : 'Osmanlı Kültür ve Uygarlığı',
      text:
          'Soru $n (ğĞüÜşŞıİöÖçÇ): \$\\frac{x^{2} + 1}{2} \\leq \\sqrt{9} \\times \\pi\$ işleminin sonucu nedir?',
      options: const [
        r'$x^2 \geq 1$',
        r'$2 \div 3$',
        r'$x \neq 0$',
        'Doğru yanıt şıkkı (ğüşıöç)',
        'Diğer seçenek',
      ],
      correctIndex: i % 5,
      explanation:
          'Çözüm $n: Değerlendirme \$2^{3} = 8\$ ve \$\\sqrt{16} = 4\$ adımlarıyla bulunur.',
      distractorTrap:
          'Tuzak $n: Öğrenciler genellikle ğüşıöç Türkçe terimi ile \$x \\neq 0\$ koşulunu karıştırır.',
      difficulty: 'medium',
      figureSvg: i == 0 ? _sampleFigureSvg : null,
    );
  });
}

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    const MistakeRepository().clearForTest();
  });

  group('TASK-161: PDF Metin Biçimlendirme, Kota ve Üretim Motoru', () {
    test('formatMathTextForPdf Türkçe karakterleri korur ve LaTeX\'i Unicode\'a çevirir', () {
      const raw =
          r'ğĞüÜşŞıİöÖçÇ — $\frac{1}{2}$, $\sqrt{16}$, $x^2 \leq y \geq z \neq 0$, $\pi \times 2 \div 4$ 🎯';
      final out = formatMathTextForPdf(raw);

      expect(out, contains('ğĞüÜşŞıİöÖçÇ'));
      expect(out, contains('1/2'));
      expect(out, contains('√16'));
      expect(out, contains('x² ≤ y ≥ z ≠ 0'));
      expect(out, contains('π × 2 ÷ 4'));
      expect(out.contains('🎯'), isFalse);
    });

    test('Türkçe karakterli, LaTeX\'li ve figureSvg\'li sorulardan geçerli %PDF- belgesi üretilir', () async {
      final questions = _buildSampleQuestions(5);
      final pdf = await TestPdfExportService.generate(
        questions: questions,
        options: const TestPdfOptions(
          title: 'Üslü Sayılar & Tarih Karma Testi (ğüşıöç)',
          examScopeLabel: 'KPSS Lisans · B Grubu',
          includeOpticalSheet: true,
          includeAnswerKey: true,
          includeSolutionsAndTraps: true,
          twoColumnLayout: true,
          dateLabel: '30.11.2026',
        ),
      );

      expect(pdf.bytes.length, greaterThan(5000));
      expect(ascii.decode(pdf.bytes.sublist(0, 5)), '%PDF-');
      expect(pdf.questionCount, 5);
      expect(pdf.truncatedCount, 0);
      expect(pdf.pageCount, greaterThanOrEqualTo(3));
      expect(pdf.fileName, startsWith('sinavist-'));
      expect(pdf.fileName, endsWith('-a4.pdf'));
    });

    test('Optik form, cevap anahtarı, çözüm ve tek/çift sütun seçenekleri çıktıyı ve sayfa sayısını değiştirir', () async {
      final questions = _buildSampleQuestions(12);

      final minimal = await TestPdfExportService.generate(
        questions: questions,
        options: const TestPdfOptions(
          title: 'Minimal Kitapçık',
          examScopeLabel: 'KPSS B Grubu',
          includeOpticalSheet: false,
          includeAnswerKey: false,
          includeSolutionsAndTraps: false,
          twoColumnLayout: true,
        ),
      );

      final withKeyAndOptical = await TestPdfExportService.generate(
        questions: questions,
        options: const TestPdfOptions(
          title: 'Optikli Kitapçık',
          examScopeLabel: 'KPSS B Grubu',
          includeOpticalSheet: true,
          includeAnswerKey: true,
          includeSolutionsAndTraps: false,
          twoColumnLayout: true,
        ),
      );

      final withSolutions = await TestPdfExportService.generate(
        questions: questions,
        options: const TestPdfOptions(
          title: 'Çözümlü Kitapçık',
          examScopeLabel: 'KPSS B Grubu',
          includeOpticalSheet: true,
          includeAnswerKey: true,
          includeSolutionsAndTraps: true,
          twoColumnLayout: true,
        ),
      );

      final singleColumn = await TestPdfExportService.generate(
        questions: questions,
        options: const TestPdfOptions(
          title: 'Büyük Punto Kitapçık',
          examScopeLabel: 'KPSS B Grubu',
          includeOpticalSheet: false,
          includeAnswerKey: false,
          includeSolutionsAndTraps: false,
          twoColumnLayout: false,
        ),
      );

      expect(withKeyAndOptical.pageCount, greaterThan(minimal.pageCount));
      expect(withSolutions.pageCount, greaterThan(withKeyAndOptical.pageCount));
      expect(singleColumn.pageCount, greaterThan(minimal.pageCount));
    });

    test('120 soru tavanı aşılınca ilk 120 soru alınır ve truncatedCount bildirilir', () async {
      final questions = _buildSampleQuestions(135);
      final clamped = TestPdfExportService.clampQuestions(questions);
      expect(clamped.items.length, 120);
      expect(clamped.truncatedCount, 15);

      final pdf = await TestPdfExportService.generate(
        questions: questions,
        options: const TestPdfOptions(
          title: '135 Soruluk Havuz',
          examScopeLabel: 'KPSS B Grubu',
          includeOpticalSheet: true,
          includeAnswerKey: true,
        ),
      );
      expect(pdf.questionCount, 120);
      expect(pdf.truncatedCount, 15);
      expect(ascii.decode(pdf.bytes.sublist(0, 5)), '%PDF-');
    });

    test('TestPdfQuotaService günlük 10 PDF kotasını uygular ve yeni günde sıfırlar', () async {
      final day1 = DateTime(2026, 11, 30, 10);
      final day2 = DateTime(2026, 12, 1, 9);

      expect(await TestPdfQuotaService.getRemainingToday(now: day1), 10);
      expect(await TestPdfQuotaService.canExportToday(now: day1), isTrue);

      for (var i = 0; i < 10; i++) {
        final rem = await TestPdfQuotaService.consumeOne(now: day1);
        expect(rem, 9 - i);
      }

      expect(await TestPdfQuotaService.getRemainingToday(now: day1), 0);
      expect(await TestPdfQuotaService.canExportToday(now: day1), isFalse);

      // Ertesi gün kota sıfırlanır
      expect(await TestPdfQuotaService.getRemainingToday(now: day2), 10);
      expect(await TestPdfQuotaService.canExportToday(now: day2), isTrue);
    });
  });

  group('TASK-161: Paywall, TestPdfExportSheet ve Ekran Bağlantıları Widget Testleri', () {
    testWidgets('PaywallScreen yeni A4 PDF çıktı avantajını listeler', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.light,
            home: const PaywallScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final featureFinder = find.text(
        'Yazdırılabilir A4 Test, Optik Form & Yanlış Defteri PDF Çıktısı',
      );
      await tester.scrollUntilVisible(
        featureFinder,
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      expect(featureFinder, findsOneWidget);
    });

    testWidgets(
      'Ücretsiz kullanıcı PDF aksiyonuna bastığında PaywallScreen açılır',
      (tester) async {
        final questions = _buildSampleQuestions(3);
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.light,
              home: QuizResultScreen(
                result: const QuizResult(
                  totalQuestions: 3,
                  correctCount: 2,
                  wrongCount: 1,
                  emptyCount: 0,
                ),
                questions: questions,
                testTitle: 'Tarih Karma Testi',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final guestContinue = find.text('Şimdilik Devam Et');
        if (guestContinue.evaluate().isNotEmpty) {
          await tester.tap(guestContinue);
          await tester.pumpAndSettle();
        }

        final btn = find.byKey(const ValueKey('quiz_result_export_pdf_button'));
        expect(btn, findsOneWidget);

        await tester.ensureVisible(btn);
        await tester.tap(btn);
        await tester.pumpAndSettle();

        expect(find.byType(PaywallScreen), findsOneWidget);
        expect(
          find.textContaining('Sınavist PRO üyelerine özeldir'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Yanlış Defteri ekranında ücretsiz kullanıcı A4 PDF butonuna basınca PaywallScreen açılır',
      (tester) async {
        const repo = MistakeRepository();
        repo.addMistake(_buildSampleQuestions(1).first);

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.light,
              home: const MistakesScreen(mistakeRepository: repo),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final btn = find.byKey(const ValueKey('mistakes_export_pdf_button'));
        expect(btn, findsOneWidget);

        await tester.ensureVisible(btn);
        await tester.tap(btn);
        await tester.pumpAndSettle();

        expect(find.byType(PaywallScreen), findsOneWidget);
      },
    );

    testWidgets(
      'PRO kullanıcıda TestPdfExportSheet açılır, kota ve 120 soru uyarısı görünür',
      (tester) async {
        final questions = _buildSampleQuestions(125);
        TestPdfOptions? capturedOptions;
        TestPdfDeliveryAction? capturedAction;

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.light,
              home: Builder(
                builder: (context) => Scaffold(
                  body: Center(
                    child: FilledButton(
                      onPressed: () => TestPdfExportSheet.openOrShowPaywall(
                        context: context,
                        isPro: true,
                        questions: questions,
                        title: 'Genel Kültür Provası',
                        examScopeLabel: 'KPSS Lisans · B Grubu',
                        generatorOverride: (qs, opts) async {
                          capturedOptions = opts;
                          return GeneratedTestPdf(
                            bytes: ascii.encode('%PDF-1.4\n'),
                            pageCount: 2,
                            questionCount: 120,
                            truncatedCount: 5,
                            fileName: 'sinavist-test-a4.pdf',
                          );
                        },
                        deliveryOverride: (pdf, action) async {
                          capturedAction = action;
                          return true;
                        },
                      ),
                      child: const Text('PDF Aç'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('PDF Aç'));
        await tester.pumpAndSettle();

        expect(find.byType(TestPdfExportSheet), findsOneWidget);
        expect(find.text('Bugün kalan: 10 / 10 PDF'), findsOneWidget);
        expect(find.textContaining('İlk 120 soru alınacak'), findsOneWidget);
        expect(find.text('Çift Sütun A4'), findsOneWidget);
        expect(find.text('Tek Sütun Büyük Punto'), findsOneWidget);

        // Tek sütun ve çözümleri ekle seçeneklerini aç
        await tester.tap(find.text('Tek Sütun Büyük Punto'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Çözüm & Çeldirici Analizlerini Ekle'));
        await tester.pumpAndSettle();

        final shareBtn = find.byKey(const ValueKey('pdf_export_share_button'));
        await tester.ensureVisible(shareBtn);
        await tester.tap(shareBtn);
        await tester.pumpAndSettle();

        expect(capturedOptions, isNotNull);
        expect(capturedOptions!.twoColumnLayout, isFalse);
        expect(capturedOptions!.includeSolutionsAndTraps, isTrue);
        expect(capturedAction, TestPdfDeliveryAction.share);
        expect(await TestPdfQuotaService.getRemainingToday(), 9);
      },
    );
  });
}
