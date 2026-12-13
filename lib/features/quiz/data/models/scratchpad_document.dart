import 'dart:ui' show Offset, Rect;

import 'package:sinavist/features/quiz/data/scratchpad_rules.dart';

/// Tek bir kalem/fosforlu/silgi çizgisi. Noktalar tuvalin sol-üstüne göre mantıksal px.
///
/// Web/Angular Karşılığı: `ScratchStroke` (`src/domain/scratchpad-document.ts`).
class ScratchStroke {
  ScratchStroke({
    required this.id,
    required this.tool,
    required this.ink,
    required this.width,
    List<Offset>? points,
  }) : points = points ?? <Offset>[];

  final String id;
  final ScratchTool tool;
  final ScratchInk ink;
  final double width;
  final List<Offset> points;
  Rect? _bounds;

  /// Kalınlığın yarısı kadar genişletilmiş sınır kutusu (silgi ön elemesi için).
  /// Çizgi bittikten sonra okunur; canlı çizgide kullanılmaz.
  Rect get bounds {
    final cached = _bounds;
    if (cached != null) return cached;
    if (points.isEmpty) return _bounds = Rect.zero;
    var minX = points.first.dx, maxX = minX;
    var minY = points.first.dy, maxY = minY;
    for (final p in points) {
      if (p.dx < minX) minX = p.dx;
      if (p.dx > maxX) maxX = p.dx;
      if (p.dy < minY) minY = p.dy;
      if (p.dy > maxY) maxY = p.dy;
    }
    return _bounds = Rect.fromLTRB(minX, minY, maxX, maxY).inflate(width / 2);
  }
}

/// Geri al / yinele yığınında tutulan temel işlem taban sınıfı.
sealed class ScratchAction {
  const ScratchAction();
}

/// Sayfaya tek bir çizgi ekleme işlemi.
final class AddStrokeAction extends ScratchAction {
  const AddStrokeAction(this.stroke);
  final ScratchStroke stroke;
}

/// Tüm çizgi silgisiyle bir veya daha fazla çizgiyi silme işlemi.
final class RemoveStrokesAction extends ScratchAction {
  const RemoveStrokesAction(this.removed);

  /// (orijinal index, çizgi) — artan index sırasıyla.
  final List<(int, ScratchStroke)> removed;
}

/// Sayfadaki tüm çizgileri temizleme işlemi.
final class ClearPageAction extends ScratchAction {
  const ClearPageAction(this.previous);
  final List<ScratchStroke> previous;
}

/// Bir karalama sayfası ve kendi geri al / yinele geçmişi (§3.3).
///
/// Web/Angular Karşılığı: `ScratchPage` sınıfı (`src/domain/scratchpad-document.ts`).
class ScratchPage {
  final List<ScratchStroke> strokes = [];
  final List<ScratchAction> _undo = [];
  final List<ScratchAction> _redo = [];

  /// Her değişiklikte artar; boyacı önbelleğinin anahtarıdır.
  int revision = 0;

  bool get isEmpty => strokes.isEmpty;
  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;

  /// Çizgiyi sayfa sonuna ekler ve geri alma geçmişine kaydeder.
  void addStroke(ScratchStroke stroke) {
    strokes.add(stroke);
    _push(AddStrokeAction(stroke));
  }

  /// Verilen kimliklere sahip çizgileri siler; hiçbiri yoksa geçmişe yazmaz.
  void removeStrokes(Set<String> ids) {
    final removed = <(int, ScratchStroke)>[];
    for (var i = 0; i < strokes.length; i++) {
      if (ids.contains(strokes[i].id)) removed.add((i, strokes[i]));
    }
    if (removed.isEmpty) return;
    strokes.removeWhere((s) => ids.contains(s.id));
    _push(RemoveStrokesAction(removed));
  }

  /// Sayfayı temizler; sayfa zaten boşsa geçmişe yazmaz.
  void clear() {
    if (strokes.isEmpty) return;
    final previous = List<ScratchStroke>.of(strokes);
    strokes.clear();
    _push(ClearPageAction(previous));
  }

  /// Son işlemi geri alır ve yinele yığınına taşır.
  void undo() {
    if (_undo.isEmpty) return;
    final action = _undo.removeLast();
    switch (action) {
      case AddStrokeAction(:final stroke):
        strokes.remove(stroke);
      case RemoveStrokesAction(:final removed):
        for (final (index, stroke) in removed) {
          strokes.insert(index, stroke);
        }
      case ClearPageAction(:final previous):
        strokes
          ..clear()
          ..addAll(previous);
    }
    _redo.add(action);
    revision++;
  }

  /// Geri alınmış son işlemi yeniden uygular.
  void redo() {
    if (_redo.isEmpty) return;
    final action = _redo.removeLast();
    switch (action) {
      case AddStrokeAction(:final stroke):
        strokes.add(stroke);
      case RemoveStrokesAction(:final removed):
        final ids = {for (final (_, s) in removed) s.id};
        strokes.removeWhere((s) => ids.contains(s.id));
      case ClearPageAction():
        strokes.clear();
    }
    _undo.add(action);
    revision++;
  }

  void _push(ScratchAction action) {
    _undo.add(action);
    if (_undo.length > ScratchpadSpec.maxUndoPerPage) _undo.removeAt(0);
    _redo.clear();
    revision++;
  }
}

/// Bir sorunun karalama belgesi (1–5 sayfa). Yalnızca bellekte yaşar.
///
/// Web/Angular Karşılığı: `ScratchpadDocument` (`src/domain/scratchpad-document.ts`).
class ScratchpadDocument {
  ScratchpadDocument(this.questionId);

  final String questionId;
  final List<ScratchPage> pages = [ScratchPage()];
  int currentPageIndex = 0;
  int _strokeSeq = 0;

  ScratchPage get currentPage => pages[currentPageIndex];

  bool get canAddPage => ScratchpadRules.canAddPage(
    pageCount: pages.length,
    lastPageEmpty: pages.last.isEmpty,
  );

  /// Belge içinde benzersiz yeni çizgi kimliği üretir (`s1`, `s2`, ...).
  String nextStrokeId() => 's${++_strokeSeq}';

  /// Koşullar sağlanıyorsa yeni boş sayfa ekler ve ona geçer.
  bool addPage() {
    if (!canAddPage) return false;
    pages.add(ScratchPage());
    currentPageIndex = pages.length - 1;
    return true;
  }

  /// Geçerli sayfa indeksini değiştirir (aralık dışıysa yok sayar).
  void goToPage(int index) {
    if (index < 0 || index >= pages.length) return;
    currentPageIndex = index;
  }
}
