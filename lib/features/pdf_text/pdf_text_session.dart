import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:pdfrx/pdfrx.dart';

import '../editing/text_edits.dart';
import 'app_fonts.dart';
import 'pdf_line.dart';
import 'pdf_text_file.dart';

/// A line the user can tap: the page and the [PdfLine.id].
typedef LinePlace = ({int page, int line});

/// Changing the text of a PDF. Changed pages are shown as pictures of what
/// will be in the saved file.
class PdfTextSession extends ChangeNotifier {
  PdfTextSession(this.source, {required this.onRefused});

  final PdfSource source;

  /// A change that would damage the page was taken back.
  final VoidCallback onRefused;

  final _edits = TextEdits<LinePlace>();
  final _lines = <int, Future<List<PdfLine>>>{};
  final _pages = <int, ({ui.Image image, Map<int, PdfRect> boxes})>{};

  ({LinePlace place, PdfLine line, PdfRect box})? selected;
  bool _isDisposed = false;

  /// The page that is being drawn again.
  bool isBusy = false;

  bool get isEmpty => _edits.isEmpty;

  ui.Image? imageOf(int page) => _pages[page]?.image;

  Future<List<PdfLine>> linesOf(int page) =>
      _lines[page] ??= readPdfLines(source, page);

  /// Null when there is no text at the point.
  Future<PdfLine?> select(int page, PdfPoint point) async {
    final lines = await linesOf(page);
    if (_isDisposed) return null;
    ({PdfLine line, PdfRect box, double distance})? best;
    for (final line in lines) {
      final box = _pages[page]?.boxes[line.id] ?? line.box;
      // A finger is larger than most letters.
      if (!box.inflate(8, 8).containsPoint(point)) continue;
      final distance = (box.center.y - point.y).abs();
      if (best == null || distance < best.distance) {
        best = (line: line, box: box, distance: distance);
      }
    }
    if (best == null) return null;
    if (best.line.canChange) {
      selected = (
        place: (page: page, line: best.line.id),
        line: best.line,
        box: best.box,
      );
      notifyListeners();
    }
    return best.line;
  }

  String get selectedText => _edits[selected!.place] ?? selected!.line.text;

  Future<void> changeSelected(String text) async {
    final place = selected!.place;
    final isChanged = text != selectedText;
    selected = null;
    if (!isChanged) return notifyListeners();
    _edits.change(place, text);
    if (await _draw(place.page) || _isDisposed) return;
    _edits.undo();
    await _draw(place.page);
    if (!_isDisposed) onRefused();
  }

  Future<void> undo() async {
    if (isBusy) return;
    final before = _edits.texts;
    _edits.undo();
    selected = null;
    final after = _edits.texts;
    for (final place in before.keys) {
      if (before[place] != after[place]) await _draw(place.page);
    }
  }

  /// The new texts by page and line.
  Map<int, LineTexts> get texts {
    final result = <int, LineTexts>{};
    for (final MapEntry(key: place, value: text) in _edits.texts.entries) {
      result.putIfAbsent(place.page, () => {})[place.line] = text;
    }
    return result;
  }

  Future<bool> _draw(int page) async {
    isBusy = true;
    notifyListeners();
    try {
      final lines = texts[page];
      final shown = lines == null ? null : await _picture(page, lines);
      if (_isDisposed) {
        shown?.image.dispose();
        return true;
      }
      _pages.remove(page)?.image.dispose();
      if (shown != null) _pages[page] = shown;
      return true;
    } catch (_) {
      return false;
    } finally {
      isBusy = false;
      if (!_isDisposed) notifyListeners();
    }
  }

  Future<({ui.Image image, Map<int, PdfRect> boxes})> _picture(
    int page,
    LineTexts lines,
  ) async {
    final changed = await showChangedPage(
      source,
      pageNumber: page,
      texts: lines,
      fontFolder: await appFontFolder(),
    );
    final done = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      changed.pixels,
      changed.width,
      changed.height,
      ui.PixelFormat.rgba8888,
      done.complete,
    );
    return (image: await done.future, boxes: changed.boxes);
  }

  Future<void> writeTo(String target) async => writePdfTexts(
    source,
    target: target,
    texts: texts,
    fontFolder: await appFontFolder(),
  );

  @override
  void dispose() {
    _isDisposed = true;
    for (final page in _pages.values) {
      page.image.dispose();
    }
    _edits.dispose();
    super.dispose();
  }
}
