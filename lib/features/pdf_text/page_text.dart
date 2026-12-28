import 'dart:ffi';
import 'dart:math';

import 'package:pdfium_dart/pdfium_dart.dart';
import 'package:pdfrx/pdfrx.dart' show PdfRect;

import '../../shared/pdf_file.dart';

/// Places are measured along the line.
typedef TextChar = ({String text, double origin, double start, double end});

/// A part of a line in one style. A PDF starts a new one for every style and
/// often for every word.
class TextPiece {
  TextPiece(this.objects, this.size, this.chars);

  /// What draws it; usually one object.
  List<FPDF_PAGEOBJECT> objects;
  final double size;
  final List<TextChar> chars;

  /// Where its text starts in the text of the line.
  int from = 0;

  late final String text = [for (final char in chars) char.text].join();
  int get to => from + text.length;
  double get start => chars.map((char) => char.start).reduce(min);
  double get end => chars.map((char) => char.end).reduce(max);
}

class TextLine {
  TextLine(this.across, this.turn);

  /// The distance of the line from the corner, against its direction.
  final double across;

  /// The direction, as an angle.
  final double turn;
  int id = 0;
  List<TextPiece> pieces = [];
  String text = '';
  bool canChange = true;

  double left = double.infinity;
  double bottom = double.infinity;
  double right = double.negativeInfinity;
  double top = double.negativeInfinity;

  PdfRect get box => PdfRect(left, top, right, bottom);
  double get start => pieces.map((piece) => piece.start).reduce(min);
  double get end => pieces.map((piece) => piece.end).reduce(max);
  double get size => pieces.first.size;

  void include(double left, double bottom, double right, double top) {
    this.left = min(this.left, left);
    this.bottom = min(this.bottom, bottom);
    this.right = max(this.right, right);
    this.top = max(this.top, top);
  }
}

typedef Matrix = ({double a, double b, double c, double d, double e, double f});

extension TextObjects on PdfFile {
  Matrix matrixOf(FPDF_PAGEOBJECT object) {
    final m = arena<FS_MATRIX>();
    pdfium.FPDFPageObj_GetMatrix(object, m);
    final FS_MATRIX(:a, :b, :c, :d, :e, :f) = m.ref;
    return (a: a, b: b, c: c, d: d, e: e, f: f);
  }

  void setMatrix(FPDF_PAGEOBJECT object, Matrix m) {
    final matrix = arena<FS_MATRIX>();
    matrix.ref
      ..a = m.a
      ..b = m.b
      ..c = m.c
      ..d = m.d
      ..e = m.e
      ..f = m.f;
    pdfium.FPDFPageObj_SetMatrix(object, matrix);
  }

  double fontSizeOf(FPDF_PAGEOBJECT object) {
    final size = arena<Float>();
    pdfium.FPDFTextObj_GetFontSize(object, size);
    return size.value;
  }

  /// The places in the page of all objects that are not inside a group.
  Map<int, int> objectsOf(FPDF_PAGE page) => {
    for (var i = 0; i < pdfium.FPDFPage_CountObjects(page); i++)
      pdfium.FPDFPage_GetObject(page, i).address: i,
  };

  /// The lines of the page, in the coordinates of PDFium.
  List<TextLine> linesOf(FPDF_PAGE page) {
    final text = pdfium.FPDFText_LoadPage(page);
    if (text == nullptr) return const [];
    try {
      return _LineReader(this, text, objectsOf(page).keys.toSet()).read();
    } finally {
      pdfium.FPDFText_ClosePage(text);
    }
  }
}

class _LineReader {
  _LineReader(this.file, this.textPage, this.pageObjects);

  final PdfFile file;
  final FPDF_TEXTPAGE textPage;

  /// The objects inside a group cannot be written again, only these.
  final Set<int> pageObjects;

  final _lines = <TextLine>[];
  TextLine? _line;
  bool _isSpacePending = false;

  /// PDFium breaks a line of single letters where it should not, so only the
  /// places decide.
  bool _isBreakPending = false;

  /// The direction of the text of the current object.
  double _ux = 1, _uy = 0;

  late final Pointer<Double> _numbers = file.arena<Double>(6);

  List<TextLine> read() {
    final count = file.pdfium.FPDFText_CountChars(textPage);
    for (var i = 0; i < count; i++) {
      _add(i);
    }
    final lines = <TextLine>[];
    for (final line in _lines) {
      if (!_joinTangled(lines, line)) lines.add(line);
    }
    lines.removeWhere((line) {
      _setText(line);
      return line.text.trim().isEmpty;
    });
    for (final (index, line) in lines.indexed) {
      line.id = index;
    }
    return lines;
  }

  void _add(int index) {
    final pdfium = file.pdfium;
    final code = pdfium.FPDFText_GetUnicode(textPage, index);
    final object = pdfium.FPDFText_GetTextObject(textPage, index);
    if (object == nullptr || pdfium.FPDFText_IsGenerated(textPage, index) > 0) {
      code == 0x0D || code == 0x0A
          ? _isBreakPending = true
          : _isSpacePending = true;
      return;
    }
    if (code == 0) return;
    final n = _numbers;
    pdfium.FPDFText_GetCharBox(textPage, index, n, n + 1, n + 2, n + 3);
    pdfium.FPDFText_GetCharOrigin(textPage, index, n + 4, n + 5);
    final (left, right, bottom, top) = (n[0], n[1], n[2], n[3]);

    final isNewPiece = _line?.pieces.last.objects.last != object;
    final m = isNewPiece ? file.matrixOf(object) : null;
    if (m != null) {
      final length = sqrt(m.a * m.a + m.b * m.b);
      _ux = length == 0 ? 1 : m.a / length;
      _uy = length == 0 ? 0 : m.b / length;
    }
    final ends = [
      for (final x in [left, right])
        for (final y in [bottom, top]) x * _ux + y * _uy,
    ];
    final isHyphen = code == 0x02 || code == 0xFFFE;
    final char = (
      text: isHyphen ? '-' : String.fromCharCode(code),
      origin: n[4] * _ux + n[5] * _uy,
      start: ends.reduce(min),
      end: ends.reduce(max),
    );
    if (m != null) _startPiece(object, m, char.start);
    _line!
      ..pieces.last.chars.add(char)
      ..include(left, bottom, right, top);
  }

  void _startPiece(FPDF_PAGEOBJECT object, Matrix m, double start) {
    final across = m.f * _ux - m.e * _uy;
    final size = file.fontSizeOf(object) * sqrt(m.c * m.c + m.d * m.d);
    var line = _line;
    if (line == null || !_continues(line, size, start, across)) {
      line = _line = TextLine(across, atan2(_uy, _ux));
      _lines.add(line);
    } else if (_isSpacePending ||
        _isBreakPending && start - line.pieces.last.end > size * 0.2) {
      final last = line.pieces.last;
      final end = last.end;
      if (last.chars.last.text != ' ') {
        last.chars.add((text: ' ', origin: end, start: end, end: end));
      }
    }
    _isSpacePending = _isBreakPending = false;
    line.pieces.add(TextPiece([object], size, []));
    final mode = file.pdfium.FPDFTextObj_GetTextRenderMode(object);
    if (!pageObjects.contains(object.address) ||
        mode == FPDF_TEXT_RENDERMODE.FPDF_TEXTRENDERMODE_INVISIBLE) {
      line.canChange = false;
    }
  }

  /// A wide gap is between two columns or two cells of a table.
  bool _continues(TextLine line, double size, double start, double across) {
    final gap = start - line.pieces.last.end;
    return (line.turn - atan2(_uy, _ux)).abs() < 0.01 &&
        gap < size * 1.6 &&
        gap > -size &&
        (across - line.across).abs() < size * 0.6;
  }

  void _setText(TextLine line) {
    final text = StringBuffer();
    for (final piece in line.pieces) {
      piece.from = text.length;
      text.write(piece.text);
    }
    line.text = text.toString();
  }

  /// Some programs draw all letters of a line first and then the signs between
  /// them. Such lines lie on each other and become one piece.
  bool _joinTangled(List<TextLine> lines, TextLine line) {
    for (final other in lines) {
      final size = max(line.size, other.size);
      final common = min(line.end, other.end) - max(line.start, other.start);
      if ((line.across - other.across).abs() > size * 0.2 ||
          (line.turn - other.turn).abs() > 0.01 ||
          common < size * 0.5) {
        continue;
      }
      other
        ..pieces = [
          _join([...other.pieces, ...line.pieces]),
        ]
        ..canChange = other.canChange && line.canChange
        ..include(line.left, line.bottom, line.right, line.top);
      return true;
    }
    return false;
  }

  TextPiece _join(List<TextPiece> pieces) {
    final first = pieces.first;
    final all = [for (final piece in pieces) ...piece.chars]
      ..sort((a, b) => a.origin.compareTo(b.origin));
    final chars = <TextChar>[];
    for (final char in all) {
      final last = chars.lastOrNull;
      if (last != null) {
        // Bold letters may be drawn twice.
        final isTwice =
            last.text == char.text &&
            char.origin - last.origin < first.size * 0.1;
        if (isTwice) continue;
        if (char.start - last.end > first.size * 0.2 &&
            last.text != ' ' &&
            char.text != ' ') {
          chars.add((
            text: ' ',
            origin: last.end,
            start: last.end,
            end: char.start,
          ));
        }
      }
      chars.add(char);
    }
    return TextPiece(
      [for (final piece in pieces) ...piece.objects],
      first.size,
      chars,
    );
  }
}
