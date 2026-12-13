import 'dart:async';
import 'dart:ui' show Offset, PointerDeviceKind;

import 'package:flutter/foundation.dart';
import 'package:sinavist/features/quiz/data/models/scratchpad_document.dart';
import 'package:sinavist/features/quiz/data/models/scratchpad_prefs.dart';
import 'package:sinavist/features/quiz/data/scratchpad_prefs_repository.dart';
import 'package:sinavist/features/quiz/data/scratchpad_rules.dart';

/// Karalama kâğıdı çalışma alanının durum denetleyicisi (`TASK-194`).
///
/// İki ayrı bildirim kanalı sunar:
/// - `ChangeNotifier` (`this`): araç, tercih, sayfa ve geçmiş değişimlerinde
///   araç çubuğunu ve kâğıt arka planını uyarır (kalem hareketinde tetiklenmez).
/// - [liveRevision] (`ValueNotifier<int>`): yalnızca mürekkep boyacısını uyarır.
///
/// Web/Angular Karşılığı: RxJS `BehaviorSubject` / Angular Signal tabanlı state servisi.
class ScratchpadController extends ChangeNotifier {
  ScratchpadController({ScratchpadPrefsRepository? prefsRepository})
    : _prefsRepository = prefsRepository ?? ScratchpadPrefsRepository();

  final ScratchpadPrefsRepository _prefsRepository;
  final Map<String, ScratchpadDocument> _documents = {};
  final ValueNotifier<int> liveRevision = ValueNotifier<int>(0);

  ScratchpadDocument? _active;
  ScratchTool _tool = ScratchTool.pen;
  ScratchpadPrefs _prefs = ScratchpadPrefs.defaults;
  ScratchStroke? _live;
  bool _strokeErasing = false;
  Offset? _lastEraserPoint;
  final Set<String> _pendingErase = {};
  int _pendingEraseVersion = 0;
  bool _stylusSeen = false;
  bool _disposed = false;

  /// İlk kalem dokunuşunda (bir kez) çağrılır; çalışma alanı bildirimi gösterir.
  VoidCallback? onFirstStylusDetected;

  ScratchTool get tool => _tool;
  ScratchpadPrefs get prefs => _prefs;
  ScratchpadDocument get document => _active!;
  ScratchPage get page => document.currentPage;
  ScratchStroke? get liveStroke => _live;
  Set<String> get pendingErase => _pendingErase;
  int get pendingEraseVersion => _pendingEraseVersion;
  bool get isDrawing => _live != null || _strokeErasing;

  /// Cihazda kayıtlı tercihleri asenkron yükler ve dinleyicilere bildirir.
  Future<void> loadPrefs() async {
    final loaded = await _prefsRepository.load();
    if (_disposed) return;
    _prefs = loaded;
    notifyListeners();
  }

  /// Etkin soruyu bağlar. SESSİZDİR (bildirim yapmaz): yalnızca
  /// `ScratchpadWorkspace.initState/didUpdateWidget` içinden çağrılır; o anda
  /// alt ağaç zaten yeniden kuruluyor.
  void attach(String questionId) {
    if (_active?.questionId == questionId) return;
    _resetLive();
    _active = _documents.putIfAbsent(
      questionId,
      () => ScratchpadDocument(questionId),
    );
  }

  // --- Araç ve tercihler (her biri notifyListeners + kalıcı kayıt) ---
  void selectTool(ScratchTool t) {
    if (_tool == t) return;
    _tool = t;
    notifyListeners();
  }

  void setPenWidth(ScratchPenWidth w) {
    _tool = ScratchTool.pen;
    _updatePrefs(_prefs.copyWith(penWidth: w));
  }

  void setPenInk(ScratchInk ink) {
    _tool = ScratchTool.pen;
    _updatePrefs(_prefs.copyWith(penInk: ink));
  }

  void setEraserMode(ScratchEraserMode m) {
    _tool = ScratchTool.eraser;
    _updatePrefs(_prefs.copyWith(eraserMode: m));
  }

  void setEraserSize(ScratchEraserSize s) {
    _tool = ScratchTool.eraser;
    _updatePrefs(_prefs.copyWith(eraserSize: s));
  }

  void setBackground(ScratchBackground b) =>
      _updatePrefs(_prefs.copyWith(background: b));

  void setStylusOnly(bool v) => _updatePrefs(_prefs.copyWith(stylusOnly: v));

  void setAutoOpen(bool v) => _updatePrefs(_prefs.copyWith(autoOpen: v));

  void markIntroSeen() {
    if (!_prefs.introSeen) _updatePrefs(_prefs.copyWith(introSeen: true));
  }

  void _updatePrefs(ScratchpadPrefs next) {
    _prefs = next;
    notifyListeners();
    unawaited(_prefsRepository.save(next));
  }

  // --- Çizim yaşam döngüsü (ScratchpadCanvas çağırır) ---
  bool beginStroke(Offset point, {required PointerDeviceKind kind}) {
    if (_active == null || isDrawing) return false;
    final isStylus =
        kind == PointerDeviceKind.stylus ||
        kind == PointerDeviceKind.invertedStylus;
    if (isStylus) _handleStylusSeen();
    if (kind == PointerDeviceKind.touch && _prefs.stylusOnly) return false;

    final effectiveTool = kind == PointerDeviceKind.invertedStylus
        ? ScratchTool.eraser
        : _tool;
    if (effectiveTool == ScratchTool.eraser &&
        _prefs.eraserMode == ScratchEraserMode.stroke) {
      _strokeErasing = true;
      _lastEraserPoint = point;
      _eraseAt(point);
      return true;
    }
    _live = ScratchStroke(
      id: document.nextStrokeId(),
      tool: effectiveTool,
      ink: _prefs.penInk,
      width: switch (effectiveTool) {
        ScratchTool.pen => ScratchpadSpec.penWidthOf(_prefs.penWidth),
        ScratchTool.highlighter => ScratchpadSpec.highlighterWidth,
        ScratchTool.eraser => ScratchpadSpec.eraserSizeOf(_prefs.eraserSize),
      },
      points: [point],
    );
    liveRevision.value++;
    return true;
  }

  void extendStroke(Offset point) {
    if (_strokeErasing) {
      final from = _lastEraserPoint ?? point;
      for (final s in ScratchpadRules.sweepSamples(
        from,
        point,
        ScratchpadSpec.strokeEraserRadius,
      )) {
        _eraseAt(s);
      }
      _lastEraserPoint = point;
      return;
    }
    final live = _live;
    if (live == null ||
        !ScratchpadRules.shouldAppendPoint(live.points.last, point)) {
      return;
    }
    live.points.add(point);
    liveRevision.value++;
  }

  void endStroke() {
    if (_strokeErasing) {
      final ids = Set<String>.of(_pendingErase);
      _resetLive();
      if (ids.isNotEmpty) page.removeStrokes(ids);
      _afterHistoryChange();
      return;
    }
    final live = _live;
    if (live == null) return;
    _live = null;
    page.addStroke(live);
    _afterHistoryChange();
  }

  void cancelStroke() {
    _resetLive();
    liveRevision.value++;
  }

  // --- Geçmiş ve sayfalar ---
  void undo() {
    if (isDrawing) return;
    page.undo();
    _afterHistoryChange();
  }

  void redo() {
    if (isDrawing) return;
    page.redo();
    _afterHistoryChange();
  }

  void clearPage() {
    if (isDrawing) return;
    page.clear();
    _afterHistoryChange();
  }

  bool addPage() {
    final ok = document.addPage();
    if (ok) _afterHistoryChange();
    return ok;
  }

  void goToPage(int index) {
    document.goToPage(index);
    _afterHistoryChange();
  }

  void _afterHistoryChange() {
    liveRevision.value++;
    notifyListeners();
  }

  void _resetLive() {
    _live = null;
    _strokeErasing = false;
    _lastEraserPoint = null;
    if (_pendingErase.isNotEmpty) {
      _pendingErase.clear();
      _pendingEraseVersion++;
    }
  }

  void _eraseAt(Offset c) {
    var changed = false;
    for (final s in page.strokes) {
      if (s.tool == ScratchTool.eraser || _pendingErase.contains(s.id)) {
        continue;
      }
      if (!s.bounds.inflate(ScratchpadSpec.strokeEraserRadius).contains(c)) {
        continue;
      }
      if (ScratchpadRules.strokeHitByEraser(
        points: s.points,
        strokeWidth: s.width,
        center: c,
        radius: ScratchpadSpec.strokeEraserRadius,
      )) {
        _pendingErase.add(s.id);
        changed = true;
      }
    }
    if (changed) {
      _pendingEraseVersion++;
      liveRevision.value++;
    }
  }

  void _handleStylusSeen() {
    if (_stylusSeen) return;
    _stylusSeen = true;
    if (_prefs.stylusPromptShown) return;
    _updatePrefs(_prefs.copyWith(stylusOnly: true, stylusPromptShown: true));
    onFirstStylusDetected?.call();
  }

  @override
  void dispose() {
    _disposed = true;
    liveRevision.dispose();
    super.dispose();
  }
}
