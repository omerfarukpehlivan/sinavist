import 'dart:async';

import 'package:flutter/material.dart';
import 'package:sinavist/core/services/pdf/test_pdf_export_service.dart';
import 'package:sinavist/core/theme/app_spacing.dart';
import 'package:sinavist/features/profile/presentation/paywall_screen.dart';
import 'package:sinavist/features/quiz/data/models/question.dart';
import 'package:sinavist/shared/widgets/adaptive_overlay.dart';
import 'package:sinavist/shared/widgets/kadro_badge.dart';
import 'package:sinavist/shared/widgets/tactile_card.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

/// A4 Test PDF çıktı eylem türü (Sistem Paylaşımı veya Yazdır / Önizle).
enum TestPdfDeliveryAction { share, print }

/// A4 Test PDF dışa aktarma penceresi (`TASK-161`).
///
/// Telefonlarda alt çekmece, tabletlerde diyalog olarak [AdaptiveOverlay.showModal]
/// üzerinden açılır. Ücretsiz (`!isPro`) kullanıcıda nazik bir PRO önizleme
/// mesajıyla [PaywallScreen] açar.
///
/// Web/Angular karşılığı: `TestPdfExportDialog` (`MatDialog` / `Sheet`).
class TestPdfExportSheet extends StatefulWidget {
  final List<Question> questions;
  final String title;
  final String examScopeLabel;
  final Future<GeneratedTestPdf> Function(
    List<Question> questions,
    TestPdfOptions options,
  )?
  generatorOverride;
  final Future<bool> Function(
    GeneratedTestPdf pdf,
    TestPdfDeliveryAction action,
  )?
  deliveryOverride;

  const TestPdfExportSheet({
    super.key,
    required this.questions,
    required this.title,
    required this.examScopeLabel,
    this.generatorOverride,
    this.deliveryOverride,
  });

  /// PRO yetkisini kontrol eder; ücretsiz kullanıcıyı [PaywallScreen]'e
  /// yönlendirir, PRO kullanıcıya A4 PDF dışa aktarma penceresini açar.
  static Future<void> openOrShowPaywall({
    required BuildContext context,
    required bool isPro,
    required List<Question> questions,
    required String title,
    required String examScopeLabel,
    String? paywallReasonMessage,
    Future<GeneratedTestPdf> Function(
      List<Question> questions,
      TestPdfOptions options,
    )?
    generatorOverride,
    Future<bool> Function(GeneratedTestPdf pdf, TestPdfDeliveryAction action)?
    deliveryOverride,
  }) async {
    if (!isPro) {
      await Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute(
          builder: (_) => PaywallScreen(
            reasonMessage: paywallReasonMessage ?? 'Yazdırılabilir A4 Test Kitapçığı, Kodlamalı Optik Form ve Cevap Anahtarı PDF çıktısı Sınavist PRO üyelerine özeldir.',
          ),
        ),
      );
      return;
    }

    if (questions.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('PDF oluşturmak için soru bulunamadı.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    await show(
      context: context,
      questions: questions,
      title: title,
      examScopeLabel: examScopeLabel,
      generatorOverride: generatorOverride,
      deliveryOverride: deliveryOverride,
    );
  }

  /// PRO kullanıcı için adaptif A4 PDF dışa aktarma penceresini açar.
  static Future<void> show({
    required BuildContext context,
    required List<Question> questions,
    required String title,
    required String examScopeLabel,
    Future<GeneratedTestPdf> Function(
      List<Question> questions,
      TestPdfOptions options,
    )?
    generatorOverride,
    Future<bool> Function(GeneratedTestPdf pdf, TestPdfDeliveryAction action)?
    deliveryOverride,
  }) {
    return AdaptiveOverlay.showModal<void>(
      context: context,
      title: 'A4 Test PDF Oluştur',
      subtitle: 'Kitapçık, kodlamalı optik form ve cevap anahtarı',
      headerIcon: PhosphorIconsDuotone.filePdf,
      headerIconColor: Theme.of(context).colorScheme.primary,
      showMobileHeader: true,
      dialogMaxWidth: 560,
      builder: (_) => TestPdfExportSheet(
        questions: questions,
        title: title,
        examScopeLabel: examScopeLabel,
        generatorOverride: generatorOverride,
        deliveryOverride: deliveryOverride,
      ),
    );
  }

  @override
  State<TestPdfExportSheet> createState() => _TestPdfExportSheetState();
}

class _TestPdfExportSheetState extends State<TestPdfExportSheet> {
  bool _twoColumnLayout = true;
  bool _includeOpticalSheet = true;
  bool _includeAnswerKey = true;
  bool _includeSolutionsAndTraps = false;

  int _remainingQuota = kDailyPdfExportLimit;
  bool _loadingQuota = true;
  bool _isGenerating = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadQuota();
  }

  Future<void> _loadQuota() async {
    try {
      final remaining = await TestPdfQuotaService.getRemainingToday();
      if (!mounted) return;
      setState(() {
        _remainingQuota = remaining;
        _loadingQuota = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingQuota = false);
    }
  }

  Future<void> _handleExport(TestPdfDeliveryAction action) async {
    if (_isGenerating) return;
    setState(() {
      _isGenerating = true;
      _errorMessage = null;
    });

    try {
      final canExport = await TestPdfQuotaService.canExportToday();
      if (!canExport) {
        if (!mounted) return;
        setState(() {
          _remainingQuota = 0;
          _isGenerating = false;
          _errorMessage =
              'Günlük ${TestPdfQuotaService.dailyLimit} PDF kotanız doldu. Yarın yeniden kullanabilirsiniz.';
        });
        return;
      }

      final options = TestPdfOptions(
        title: widget.title,
        examScopeLabel: widget.examScopeLabel,
        twoColumnLayout: _twoColumnLayout,
        includeOpticalSheet: _includeOpticalSheet,
        includeAnswerKey: _includeAnswerKey,
        includeSolutionsAndTraps: _includeSolutionsAndTraps,
      );

      final generated = widget.generatorOverride != null
          ? await widget.generatorOverride!(widget.questions, options)
          : await TestPdfExportService.generate(
              questions: widget.questions,
              options: options,
            );

      final remainingAfter = await TestPdfQuotaService.consumeOne();
      if (!mounted) return;
      setState(() {
        _remainingQuota = remainingAfter;
      });

      if (widget.deliveryOverride != null) {
        await widget.deliveryOverride!(generated, action);
      } else if (action == TestPdfDeliveryAction.share) {
        await TestPdfExportService.sharePdf(generated);
      } else {
        await TestPdfExportService.printPdf(generated);
      }

      if (!mounted) return;
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'PDF oluşturulurken bir sorun oluştu: $e';
      });
    } finally {
      if (mounted) {
        setState(() => _isGenerating = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final clamped = TestPdfExportService.clampQuestions(widget.questions);
    final isQuotaExhausted = !_loadingQuota && _remainingQuota <= 0;

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TactileCard(
              backgroundColor: colorScheme.surfaceContainerLow,
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          widget.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: colorScheme.onSurface,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      KadroBadge(
                        label: '${clamped.items.length} Soru',
                        tone: KadroBadgeTone.primary,
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      KadroBadge(
                        label: widget.examScopeLabel,
                        tone: KadroBadgeTone.neutral,
                      ),
                      KadroBadge(
                        label: _loadingQuota
                            ? 'Kota kontrol ediliyor...'
                            : 'Bugün kalan: $_remainingQuota / ${TestPdfQuotaService.dailyLimit} PDF',
                        icon: PhosphorIconsRegular.printer,
                        tone: isQuotaExhausted
                            ? KadroBadgeTone.error
                            : KadroBadgeTone.secondary,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (clamped.truncatedCount > 0) ...[
              AppSpacing.gapSm,
              TactileCard(
                backgroundColor: colorScheme.tertiaryContainer,
                borderColor: colorScheme.tertiary,
                lipColor: colorScheme.tertiary,
                padding: const EdgeInsets.all(10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    PhosphorIcon(
                      PhosphorIconsFill.info,
                      size: 18,
                      color: colorScheme.onTertiaryContainer,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Tek seferde en fazla ${TestPdfExportService.maxQuestions} soru dışa aktarılabilir. İlk ${clamped.items.length} soru alınacak (${clamped.truncatedCount} soru hariç tutuldu).',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onTertiaryContainer,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            AppSpacing.gapMd,
            Text(
              'Sayfa Düzeni',
              style: theme.textTheme.labelLarge?.copyWith(
                color: colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 6),
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment<bool>(
                  value: true,
                  icon: PhosphorIcon(PhosphorIconsRegular.columns, size: 16),
                  label: Text('Çift Sütun A4'),
                ),
                ButtonSegment<bool>(
                  value: false,
                  icon: PhosphorIcon(PhosphorIconsRegular.textAa, size: 16),
                  label: Text('Tek Sütun Büyük Punto'),
                ),
              ],
              selected: {_twoColumnLayout},
              onSelectionChanged: _isGenerating
                  ? null
                  : (selected) {
                      setState(() => _twoColumnLayout = selected.first);
                    },
            ),
            AppSpacing.gapSm,
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: Text(
                'Kodlamalı Optik Form Ekle',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: Text(
                'A-E kabarcıklı optik cevap sayfası ekler.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              value: _includeOpticalSheet,
              onChanged: _isGenerating
                  ? null
                  : (v) => setState(() => _includeOpticalSheet = v),
            ),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: Text(
                'Cevap Anahtarı Ekle',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: Text(
                'Arka sayfada kompakt 1-A, 2-B anahtar tablosu sunar.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              value: _includeAnswerKey,
              onChanged: _isGenerating
                  ? null
                  : (v) => setState(() => _includeAnswerKey = v),
            ),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: Text(
                'Çözüm & Çeldirici Analizlerini Ekle',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: Text(
                'Her soru için çözüm ve ÖSYM Çeldirici Tuzağı kutusu ekler.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              value: _includeSolutionsAndTraps,
              onChanged: _isGenerating
                  ? null
                  : (v) => setState(() => _includeSolutionsAndTraps = v),
            ),
            if (_errorMessage != null) ...[
              AppSpacing.gapSm,
              Text(
                _errorMessage!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.error,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            AppSpacing.gapMd,
            FilledButton.icon(
              key: const ValueKey('pdf_export_share_button'),
              onPressed: (_isGenerating || isQuotaExhausted)
                  ? null
                  : () => _handleExport(TestPdfDeliveryAction.share),
              icon: _isGenerating
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const PhosphorIcon(
                      PhosphorIconsBold.shareNetwork,
                      size: 18,
                    ),
              label: Text(
                _isGenerating
                    ? 'A4 PDF Hazırlanıyor...'
                    : 'PDF Oluştur ve Paylaş',
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              key: const ValueKey('pdf_export_print_button'),
              onPressed: (_isGenerating || isQuotaExhausted)
                  ? null
                  : () => _handleExport(TestPdfDeliveryAction.print),
              icon: const PhosphorIcon(PhosphorIconsRegular.printer, size: 18),
              label: const Text('Yazdır / PDF Önizle'),
            ),
          ],
        ),
      ),
    );
  }
}
