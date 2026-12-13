import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sinavist/core/services/offline_download_service.dart';
import 'package:sinavist/core/widgets/test_pdf_export_sheet.dart';
import 'package:sinavist/features/exams/data/models/exam_selection.dart';
import 'package:sinavist/features/exams/data/models/mock_exam_blueprint.dart';
import 'package:sinavist/features/profile/data/user_preferences_notifier.dart';
import 'package:sinavist/features/profile/presentation/paywall_screen.dart';
import 'package:sinavist/features/quiz/data/models/question.dart';
import 'package:sinavist/features/quiz/data/models/quiz_mode.dart';
import 'package:sinavist/features/quiz/data/question_repository.dart';
import 'package:sinavist/features/quiz/presentation/quiz_screen.dart';
import 'package:sinavist/shared/widgets/kadro_confirm_dialog.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

/// Bir [MockExamBlueprint] şablonu için çevrimdışı indirme paket anahtarını döner.
///
/// Sabit denemelerde (`TASK-190`) anahtar deneme kimliğinden türetilir
/// (`exam_sinavist_gygk_01`); eski dinamik paket anahtarları kaldırılmıştır.
String blueprintPackageIdFor(MockExamBlueprint blueprint) =>
    'exam_${blueprint.fixedExamId ?? blueprint.id}';

/// Deneme sınavı başlatılmadan önce PRO erişimi, çevrimdışı durum ve çok bölümlü
/// şablonlarda soru havuzu doluluk kontrolünü ortak yöneten yardımcı.
///
/// Angular/Web Karşılığı: Denemeye girmeden ön koşulları (`ProGuard`, `PoolReadyGuard`)
/// çalıştıran paylaşımlı navigasyon servisi (`ExamLauncherService`).
Future<void> launchBlueprintExamWithGuard({
  required BuildContext context,
  required WidgetRef ref,
  required MockExamBlueprint blueprint,
  required ExamSelection selection,
  String? customTitle,
  bool? applyExtraTime,
  bool isBranchMock = false,
  VoidCallback? onCompleted,
  String? taskId,
}) async {
  if (blueprint.isComingSoon) {
    await KadroConfirmDialog.alert(
      context,
      icon: PhosphorIconsRegular.hourglassMedium,
      title: 'Çok Yakında',
      message:
          '${blueprint.title} hazırlanıyor. Şimdilik branş denemeleri ve konu testleriyle çalışabilirsiniz.',
      buttonLabel: 'Tamam',
    );
    return;
  }

  final isUserPro = ref.read(userPreferencesProvider).isPro;
  if (blueprint.isProOnly && !isUserPro) {
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(
        builder: (_) => PaywallScreen(
          reasonMessage:
              '${blueprint.title} ve tüm Türkiye Geneli KPSS Deneme Sınavları Sınavist PRO üyelerine özeldir.',
        ),
      ),
    );
    return;
  }

  final packageId = blueprintPackageIdFor(blueprint);
  final effectiveTitle = customTitle ?? blueprint.title;
  final isOnline = ref.read(isOnlineProvider);
  final isDownloaded = ref.read(downloadedPackagesProvider).contains(packageId);

  if (!isOnline) {
    if (isDownloaded) {
      final questions = await ref
          .read(offlineDownloadServiceProvider)
          .getDownloadedQuestions(packageId);
      if (!context.mounted) return;
      Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute(
          builder: (_) => QuizScreen(
            questions: Question.visibleInDownload(
              questions ?? const [],
              selection,
            ),
            blueprint: blueprint,
            examSelection: selection,
            applyExtraTime: applyExtraTime,
            isBranchMock: isBranchMock,
            customTitle: '$effectiveTitle (Çevrimdışı)',
            mode: QuizMode.exam,
            onCompleted: onCompleted,
            taskId: taskId,
          ),
        ),
      );
      return;
    }

    await KadroConfirmDialog.alert(
      context,
      icon: PhosphorIconsRegular.wifiSlash,
      title: 'İnternet Bağlantısı Yok',
      message: 'Bu denemeyi internetsiz çözebilmek için internet varken Sınavist PRO ile indirmiş olmanız gerekir.',
      buttonLabel: 'Tamam',
      secondaryButtonLabel: "Sınavist PRO'ya Geç",
      onSecondaryPressed: () {
        if (!context.mounted) return;
        Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute(
            builder: (_) => const PaywallScreen(
              reasonMessage: 'Çevrimdışı soru ve deneme indirme özelliği Sınavist PRO üyelerine özeldir.',
            ),
          ),
        );
      },
    );
    return;
  }

  final generated = await ref
      .read(questionRepositoryProvider)
      .generateMockExamFromBlueprint(blueprint, selection: selection);
  if (!context.mounted) return;

  if (generated.questions.isEmpty) {
    await KadroConfirmDialog.alert(
      context,
      icon: PhosphorIconsRegular.hourglassMedium,
      title: 'Soru Havuzu Hazırlanıyor',
      message: blueprint.isFixedExam
          ? '${blueprint.title} şu an yüklenemedi. İnternet bağlantınızı kontrol edip tekrar deneyin.'
          : '${blueprint.title} kapsamındaki bölüm soruları henüz yüklenmedi. Şimdilik konu testleriyle çalışabilirsiniz.',
      buttonLabel: 'Tamam',
    );
    return;
  }

  if (generated.hasMissingSections) {
    final missingList = generated.missingSections.join(', ');
    final proceed = await KadroConfirmDialog.confirm(
      context,
      icon: PhosphorIconsRegular.warningCircle,
      title: 'Eksik Bölüm Uyarısı',
      message:
          'Bu denemedeki bazı bölümler ($missingList) için soru havuzu henüz yüklenmedi. Hazır olan ${generated.questions.length} soru ile devam etmek ister misiniz?',
      cancelLabel: 'Vazgeç',
      confirmLabel: 'Mevcut Sorularla Başlat',
    );
    if (!proceed || !context.mounted) return;
  }

  Navigator.of(context, rootNavigator: true).push(
    MaterialPageRoute(
      builder: (_) => QuizScreen(
        questions: generated.questions,
        prebuiltSectionRanges: generated.sectionRanges,
        blueprint: blueprint,
        examSelection: selection,
        applyExtraTime: applyExtraTime,
        isBranchMock: isBranchMock,
        customTitle: effectiveTitle,
        mode: QuizMode.exam,
        onCompleted: onCompleted,
        taskId: taskId,
      ),
    ),
  );
}

/// Seçili deneme veya branş denemesi şablonunu A4 Kitapçık & Optik PDF olarak
/// dışa aktarmak için PRO/havuz kontrolü yapar ve [TestPdfExportSheet] açar (`TASK-161`).
Future<void> exportBlueprintPdfWithGuard({
  required BuildContext context,
  required WidgetRef ref,
  required MockExamBlueprint blueprint,
  required ExamSelection selection,
  String? customTitle,
}) async {
  if (blueprint.isComingSoon) {
    await KadroConfirmDialog.alert(
      context,
      icon: PhosphorIconsRegular.hourglassMedium,
      title: 'Çok Yakında',
      message: '${blueprint.title} kapsamındaki soru havuzu hazırlanıyor.',
      buttonLabel: 'Tamam',
    );
    return;
  }

  final effectiveTitle = customTitle ?? blueprint.title;
  final isUserPro = ref.read(userPreferencesProvider).isPro;
  if (!isUserPro) {
    await TestPdfExportSheet.openOrShowPaywall(
      context: context,
      isPro: false,
      questions: const [],
      title: effectiveTitle,
      examScopeLabel: selection.displayTitle,
      paywallReasonMessage:
          '$effectiveTitle denemesini yazdırılabilir A4 kitapçık ve optik formla PDF olarak indirmek Sınavist PRO üyelerine özeldir.',
    );
    return;
  }

  final packageId = blueprintPackageIdFor(blueprint);
  final isOnline = ref.read(isOnlineProvider);
  final isDownloaded = ref.read(downloadedPackagesProvider).contains(packageId);

  if (!isOnline && isDownloaded) {
    final questions = await ref
        .read(offlineDownloadServiceProvider)
        .getDownloadedQuestions(packageId);
    if (!context.mounted) return;
    await TestPdfExportSheet.show(
      context: context,
      questions: Question.visibleInDownload(questions ?? const [], selection),
      title: effectiveTitle,
      examScopeLabel: selection.displayTitle,
    );
    return;
  }

  final generated = await ref
      .read(questionRepositoryProvider)
      .generateMockExamFromBlueprint(blueprint, selection: selection);
  if (!context.mounted) return;

  if (generated.questions.isEmpty) {
    await KadroConfirmDialog.alert(
      context,
      icon: PhosphorIconsRegular.hourglassMedium,
      title: 'Soru Havuzu Hazırlanıyor',
      message: '$effectiveTitle için henüz dışa aktarılacak soru bulunamadı.',
      buttonLabel: 'Tamam',
    );
    return;
  }

  await TestPdfExportSheet.show(
    context: context,
    questions: generated.questions,
    title: effectiveTitle,
    examScopeLabel: selection.displayTitle,
  );
}
