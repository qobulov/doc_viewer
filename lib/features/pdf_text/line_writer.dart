import 'dart:ffi';
import 'dart:math';

import 'package:pdfium_dart/pdfium_dart.dart';

import '../../shared/pdf_file.dart';
import 'page_text.dart';
import 'piece_writer.dart';

/// Changes lines of a page. Only the pieces with other text are written again,
/// so a bold word stays bold; what comes after them moves along the line.
class LineWriter {
  LineWriter(
    this.file,
    this.page,
    this.lines, {
    required String fontFolder,
    required Set<int> fragile,
  }) : _pieces = PieceWriter(file, page, fontFolder) {
    final indexes = file.objectsOf(page);
    for (final line in lines) {
      line.pieces.forEach(_pieces.learn);
    }
    for (final line in lines) {
      for (final piece in line.pieces) {
        final isFragile = piece.objects.any(
          (object) => fragile.contains(indexes[object.address]),
        );
        if (isFragile) _pieces.protect(piece);
      }
    }
    final width = file.pdfium.FPDF_GetPageWidthF(page);
    final corner = file.cornerOf(page).x;
    _middle = corner + width / 2;
    _textLeft = lines.map((line) => line.left).fold(double.infinity, min);
    final textRight = lines.map((line) => line.right).fold(0.0, max);
    // The margins are usually the same on both sides.
    _limit = max(textRight, 2 * corner + width - _textLeft);
  }

  final PdfFile file;
  final FPDF_PAGE page;
  final List<TextLine> lines;
  final PieceWriter _pieces;

  late final double _middle;
  late final double _textLeft;
  late final double _limit;

  /// Returns the box of the line afterwards; null when nothing is left of it.
  TextLine? change(TextLine line, String text) {
    final old = line.text;
    if (text == old) return line;
    var same = 0;
    final shorter = min(old.length, text.length);
    while (same < shorter && old[same] == text[same]) {
      same++;
    }
    var sameEnd = 0;
    while (sameEnd < shorter - same &&
        old[old.length - 1 - sameEnd] == text[text.length - 1 - sameEnd]) {
      sameEnd++;
    }
    final (first, last) = _touched(line, same, old.length - sameEnd);
    _rewrite(line, first, last, text);
    return _fit(line, [for (final piece in line.pieces) ...piece.objects]);
  }

  /// The pieces between the two places in the old text. Text added between two
  /// words goes to the word it touches.
  (int, int) _touched(TextLine line, int from, int to) {
    final pieces = line.pieces;
    if (from == to) {
      var index = pieces.indexWhere((p) => p.from < from && from <= p.to);
      if (index < 0) index = pieces.indexWhere((p) => from <= p.from);
      if (index < 0) index = pieces.length - 1;
      return (index, index);
    }
    var first = pieces.indexWhere((p) => p.to > from);
    if (first < 0) first = pieces.length - 1;
    var last = pieces.lastIndexWhere((p) => p.from < to);
    if (last < first) last = first;
    return (first, last);
  }

  void _rewrite(TextLine line, int first, int last, String text) {
    final piece = line.pieces[first];
    final end = line.pieces[last];
    final after = line.text.length - end.to;
    final part = text.substring(piece.from, text.length - after);
    final oldEnd = _pieces.endOf(end);
    final newEnd = _pieces.write(piece, part);
    for (final other in line.pieces.getRange(first + 1, last + 1)) {
      other.objects.forEach(_pieces.remove);
      other.objects = const [];
    }
    for (final next in line.pieces.skip(last + 1)) {
      for (final object in next.objects) {
        _moveAlong(object, newEnd - oldEnd);
      }
    }
  }

  void _moveAlong(FPDF_PAGEOBJECT object, double distance) {
    final m = file.matrixOf(object);
    final length = sqrt(m.a * m.a + m.b * m.b);
    if (length == 0) return;
    file.setMatrix(object, (
      a: m.a,
      b: m.b,
      c: m.c,
      d: m.d,
      e: m.e + distance * m.a / length,
      f: m.f + distance * m.b / length,
    ));
  }

  TextLine? _fit(TextLine line, List<FPDF_PAGEOBJECT> objects) {
    var box = _boxOf(line, objects);
    final isLevel = objects.every((object) => file.matrixOf(object).b == 0);
    if (box == null || !isLevel) return box;
    final isCentered =
        ((line.left + line.right) / 2 - _middle).abs() < 3 &&
        line.left > _textLeft + 20;
    if (isCentered) {
      final shift = _middle - (box.left + box.right) / 2;
      for (final object in objects) {
        _moveAlong(object, shift);
      }
      box = _boxOf(line, objects)!;
    }
    // Narrower letters rather than text outside the page.
    if (box.right <= _limit + 1) return box;
    final left = max(box.left, _textLeft);
    final ratio = (_limit - left) / (box.right - box.left);
    for (final object in objects) {
      final m = file.matrixOf(object);
      file.setMatrix(object, (
        a: m.a * ratio,
        b: m.b,
        c: m.c * ratio,
        d: m.d,
        e: left + (m.e - box.left) * ratio,
        f: m.f,
      ));
    }
    return _boxOf(line, objects);
  }

  TextLine? _boxOf(TextLine line, List<FPDF_PAGEOBJECT> objects) {
    final result = TextLine(line.across, line.turn);
    final box = file.arena<Float>(4);
    for (final object in objects) {
      if (file.pdfium.FPDFPageObj_GetBounds(
                object,
                box,
                box + 1,
                box + 2,
                box + 3,
              ) ==
              0 ||
          box[2] <= box[0]) {
        continue;
      }
      result.include(box[0], box[1], box[2], box[3]);
    }
    return result.right < result.left ? null : result;
  }
}
