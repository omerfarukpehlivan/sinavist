import 'package:flutter/widgets.dart';

/// Tanıtım turunda vurgulanabilen öğelerin kimlikleri.
abstract final class TourAnchorIds {
  static const String homeDailyPlan = 'home.daily_plan';
  static const String navLessons = 'nav.lessons';
  static const String navPractice = 'nav.practice';
  static const String navExams = 'nav.exams';
  static const String navStats = 'nav.stats';
  static const String topBarTugrul = 'top_bar.tugrul';
  static const String topBarGoal = 'top_bar.goal';

  static const String quizMode = 'quiz.mode';
  static const String quizScratchpad = 'quiz.scratchpad';
  static const String quizBookmark = 'quiz.bookmark';
  static const String quizReport = 'quiz.report';

  static const String flashcardFace = 'flashcards.face';
  static const String flashcardActions = 'flashcards.actions';

  static const String statsLeague = 'stats.league';

  static const String topicLessonCard = 'topic_tests.lesson_card';
}

/// Alt öğesini tur için işaretleyen sarmalayıcı.
///
/// `GlobalKey` kullanmaz: aynı kimlik iki yerde aynı anda çizilse bile hata
/// vermez, en son yerleşen ve hâlâ ekranda olan öğe kullanılır.
///
/// Web/Angular karşılığı: `[tourAnchor]="'nav.lessons'"` öznitelik direktifi.
class TourAnchor extends StatefulWidget {
  final String id;
  final Widget child;

  /// Vurgu alanını ölçülen kutunun dışına genişletir (örn. raydaki ikonun
  /// altındaki etiketi de kapsamak için).
  final EdgeInsets inflate;

  const TourAnchor({
    super.key,
    required this.id,
    required this.child,
    this.inflate = EdgeInsets.zero,
  });

  @override
  State<TourAnchor> createState() => _TourAnchorState();
}

class _TourAnchorState extends State<TourAnchor> {
  @override
  void initState() {
    super.initState();
    TourAnchorRegistry._register(widget.id, this);
  }

  @override
  void didUpdateWidget(covariant TourAnchor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.id != widget.id) {
      TourAnchorRegistry._unregister(oldWidget.id, this);
      TourAnchorRegistry._register(widget.id, this);
    }
  }

  @override
  void dispose() {
    TourAnchorRegistry._unregister(widget.id, this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Ekrandaki [TourAnchor]'ların kaydı.
abstract final class TourAnchorRegistry {
  static final Map<String, List<_TourAnchorState>> _anchors = {};

  static void _register(String id, _TourAnchorState state) {
    (_anchors[id] ??= []).add(state);
  }

  static void _unregister(String id, _TourAnchorState state) {
    final list = _anchors[id];
    list?.remove(state);
    if (list != null && list.isEmpty) _anchors.remove(id);
  }

  /// Kimliğe ait, ekranda çizilmiş ve görünür boyutu olan son öğenin bağlamı.
  static BuildContext? contextFor(String id) {
    final list = _anchors[id];
    if (list == null) return null;
    for (final state in list.reversed) {
      if (!state.mounted) continue;
      final box = state.context.findRenderObject();
      if (box is RenderBox && box.attached && box.hasSize) {
        if (box.size.width > 0 && box.size.height > 0) return state.context;
      }
    }
    return null;
  }

  /// Öğenin [ancestor] koordinatlarındaki vurgu dikdörtgeni (yoksa `null`).
  static Rect? rectFor(String id, {RenderBox? ancestor}) {
    final ctx = contextFor(id);
    if (ctx == null) return null;
    final box = ctx.findRenderObject() as RenderBox;
    final inflate = (ctx.widget as TourAnchor).inflate;
    final topLeft = box.localToGlobal(Offset.zero, ancestor: ancestor);
    final rect = topLeft & box.size;
    return inflate.inflateRect(rect);
  }
}
