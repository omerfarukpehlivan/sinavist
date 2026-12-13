import 'package:sinavist/features/tour/data/tour_progress.dart';
import 'package:sinavist/features/tour/presentation/tour_anchor.dart';
import 'package:sinavist/features/tour/presentation/tour_models.dart';
import 'package:sinavist/shared/widgets/tugrul_avatar.dart';

/// Uygulamadaki tüm tanıtım turlarının metinleri ("siz" dili).
abstract final class TourDefinitions {
  /// Kurulumdan sonra Ana Sayfa'da bir kez açılan karşılama turu.
  static const TourDefinition welcome = TourDefinition(
    id: TourIds.welcome,
    ctaLabel: 'İlk Testimi Çöz',
    secondaryLabel: 'Kendim Keşfedeyim',
    steps: [
      TourStep(
        anchorId: TourAnchorIds.homeDailyPlan,
        title: 'Bugünün planı hazır',
        body:
            'Sınavınıza ve seçtiğiniz tempoya göre her gün yeni görevler '
            'hazırlanır. Bir göreve dokunduğunuzda doğrudan başlarsınız.',
        mood: TugrulMood.planner,
      ),
      TourStep(
        anchorId: TourAnchorIds.navLessons,
        title: 'Dersler',
        body:
            'Her konunun anlatımını okuyup hemen ardından o konunun '
            'testlerini çözebilirsiniz.',
        mood: TugrulMood.history,
        padding: 2,
      ),
      TourStep(
        anchorId: TourAnchorIds.navPractice,
        title: 'Pratik',
        body:
            'Bilgi kartları, yanlış defteri, harita atölyesi ve kısa '
            'oyunlarla öğrendiklerinizi pekiştirin.',
        mood: TugrulMood.practice,
        padding: 2,
      ),
      TourStep(
        anchorId: TourAnchorIds.navExams,
        title: 'Denemeler',
        body:
            'Gerçek sınav süresiyle deneme çözün. Yarıda bırakırsanız '
            'kaldığınız yerden devam edebilirsiniz.',
        mood: TugrulMood.exam,
        padding: 2,
      ),
      TourStep(
        anchorId: TourAnchorIds.navStats,
        title: 'İstatistik',
        body:
            'Netlerinizin gelişimini, zayıf derslerinizi ve lig '
            'durumunuzu buradan takip edin.',
        mood: TugrulMood.analyst,
        padding: 2,
      ),
      TourStep(
        anchorId: TourAnchorIds.topBarTugrul,
        title: 'Takıldığınızda bana dokunun',
        body:
            'Size KPSS çalışma taktikleri veririm. Yanımdaki sayaç da '
            'bugünkü soru hedefinizi gösterir. Hazırsanız ilk testinizi '
            'birlikte çözelim!',
        mood: TugrulMood.coach,
        circular: true,
      ),
    ],
  );

  /// İlk test ekranında araçları tanıtan kısa tur.
  static const TourDefinition quiz = TourDefinition(
    id: TourIds.quiz,
    steps: [
      TourStep(
        anchorId: TourAnchorIds.quizMode,
        title: 'Öğrenme ve Sınav modu',
        body:
            'Öğrenme modunda her sorudan sonra çözümü görürsünüz. Sınav '
            'modunda cevaplar test sonunda açıklanır. Dokunarak '
            'değiştirebilirsiniz.',
        mood: TugrulMood.exam,
      ),
      TourStep(
        anchorId: TourAnchorIds.quizScratchpad,
        title: 'Karalama defteri',
        body:
            'İşlem gerektiren sorularda ekranın üzerine kalemle not '
            'alabilirsiniz.',
        mood: TugrulMood.math,
      ),
      TourStep(
        anchorId: TourAnchorIds.quizBookmark,
        title: 'Soruyu işaretleyin',
        body:
            'Emin olmadığınız soruları işaretleyin; soru paletinden '
            'kolayca geri dönersiniz.',
        mood: TugrulMood.detective,
      ),
      TourStep(
        anchorId: TourAnchorIds.quizReport,
        title: 'Hatalı soru mu gördünüz?',
        body:
            'Buradan bize bildirin, en kısa sürede inceleyip '
            'düzeltelim.',
        mood: TugrulMood.coach,
        padding: 2,
      ),
    ],
  );

  /// İlk bilgi kartı oturumunda kartların nasıl çalıştığını anlatır.
  static const TourDefinition flashcards = TourDefinition(
    id: TourIds.flashcards,
    steps: [
      TourStep(
        anchorId: TourAnchorIds.flashcardFace,
        title: 'Kartı çevirin',
        body:
            'Önce soruyu okuyup cevabı aklınızdan söyleyin, sonra karta '
            'dokunarak arka yüzünü görün.',
        mood: TugrulMood.practice,
      ),
      TourStep(
        anchorId: TourAnchorIds.flashcardActions,
        title: 'Biliyorum mu, tekrar mı?',
        body:
            'Bildiğiniz kartlar daha seyrek, zorlandıklarınız daha sık '
            'karşınıza çıkar. Vadesi gelenleri "Bugün Tekrar" ile '
            'çalışabilirsiniz.',
        mood: TugrulMood.coach,
      ),
    ],
  );

  /// İstatistik sekmesine ilk girişte lig sistemini anlatır.
  static const TourDefinition stats = TourDefinition(
    id: TourIds.stats,
    steps: [
      TourStep(
        anchorId: TourAnchorIds.statsLeague,
        title: 'Lig yolculuğunuz',
        body:
            'Çözdüğünüz her soru size XP kazandırır. XP\'niz arttıkça '
            'Bronz Lig\'den Gümüş, Altın ve Müsteşar Ligi\'ne yükselirsiniz.',
        mood: TugrulMood.analyst,
      ),
    ],
  );

  /// İlk konu test listesinde konu anlatımı kartını gösterir.
  static const TourDefinition topicTests = TourDefinition(
    id: TourIds.topicTests,
    steps: [
      TourStep(
        anchorId: TourAnchorIds.topicLessonCard,
        title: 'Önce konu anlatımı',
        body:
            'Teste başlamadan önce konunun özetini buradan okuyabilirsiniz. '
            'Konuyu biliyorsanız doğrudan testlere geçin.',
        mood: TugrulMood.history,
      ),
    ],
  );
}
