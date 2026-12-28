import 'dart:ffi';
import 'dart:io';
import 'dart:math';

import 'package:ffi/ffi.dart';
import 'package:pdfium_dart/pdfium_dart.dart';

import '../../shared/pdf_file.dart';
import 'page_text.dart';

/// Writes new text with the font of a piece. Most PDFs carry only the letters
/// they use, so a letter may be missing; the text then gets a similar font.
class PieceWriter {
  PieceWriter(this.file, this.page, this.fontFolder);

  final PdfFile file;
  final FPDF_PAGE page;

  /// Has the files of the fonts of the app.
  final String fontFolder;
  final _appFonts = <String, FPDF_FONT>{};

  /// Letters that are on the page, by the address of their font.
  final _seen = <int, Set<int>>{};
  final _emptyBoxes = <int, Set<int>>{};

  PDFium get _pdfium => file.pdfium;

  void learn(TextPiece piece) => _seen
      .putIfAbsent(_fontOf(piece).address, () => {})
      .addAll(piece.text.runes);

  FPDF_FONT _fontOf(TextPiece piece) =>
      _pdfium.FPDFTextObj_GetFont(piece.objects.first);

  /// Puts [text] in place of the text of [piece] and returns its end.
  double write(TextPiece piece, String text) {
    var font = _fontOf(piece);
    final hasLetters = _has(font, text.replaceAll(' ', ''));
    if (!hasLetters) font = _similar(font);
    final spacing = _spacingOf(piece);
    var place = piece.chars.first.origin;
    final chars = <(int, double)>[];
    for (final character in text.runes) {
      chars.add((character, place));
      place += _advance(piece, font, character);
      place += character == 0x20 ? spacing.word : spacing.letter;
    }
    _draw(piece, font, chars);
    return place;
  }

  /// Draws the same text at the same places, but with nothing between the
  /// letters that PDFium would forget.
  void protect(TextPiece piece) => _draw(piece, _fontOf(piece), [
    for (final char in piece.chars) (char.text.runes.first, char.origin),
  ]);

  /// The end of the old text, measured in the same way as in [write].
  double endOf(TextPiece piece) {
    final font = _fontOf(piece);
    final last = piece.chars.last;
    final spacing = _spacingOf(piece);
    return last.origin +
        _advance(piece, font, last.text.runes.first) +
        (last.text == ' ' ? spacing.word : spacing.letter);
  }

  void remove(FPDF_PAGEOBJECT object) {
    _pdfium.FPDFPage_RemoveObject(page, object);
    _pdfium.FPDFPageObj_Destroy(object);
  }

  // --- Places ---

  double _advance(TextPiece piece, FPDF_FONT font, int character) {
    final m = file.matrixOf(piece.objects.first);
    final size = file.fontSizeOf(piece.objects.first);
    final width = _width(font, character, size);
    // Some fonts have no space: their PDFs only leave a gap.
    final isMissing = width == 0 && character == 0x20;
    return (isMissing ? size * 0.28 : width) * sqrt(m.a * m.a + m.b * m.b);
  }

  /// What the PDF adds after letters and after spaces.
  ({double letter, double word}) _spacingOf(TextPiece piece) {
    final font = _fontOf(piece);
    final letters = <double>[];
    final words = <double>[];
    for (var i = 0; i + 1 < piece.chars.length; i++) {
      final char = piece.chars[i];
      final extra =
          piece.chars[i + 1].origin -
          char.origin -
          _advance(piece, font, char.text.runes.first);
      (char.text == ' ' ? words : letters).add(extra);
    }
    double middle(List<double> values) {
      if (values.isEmpty) return 0;
      values.sort();
      final value = values[values.length ~/ 2];
      // Less is kerning and not on purpose.
      return value.abs() < piece.size * 0.01 ? 0 : value;
    }

    final letter = middle(letters);
    return (letter: letter, word: words.isEmpty ? letter : middle(words));
  }

  // --- Fonts ---

  double _width(FPDF_FONT font, int character, double size) {
    final width = file.arena<Float>();
    final isKnown = _pdfium.FPDFFont_GetGlyphWidth(
      font,
      character,
      size,
      width,
    );
    return isKnown == 0 ? 0 : width.value;
  }

  bool _has(FPDF_FONT font, String text) {
    final seen = _seen[font.address] ?? const {};
    return text.runes.every((character) {
      if (seen.contains(character)) return true;
      final segments = _segments(font, character);
      return segments > 0 &&
          _width(font, character, 1) > 0 &&
          !_emptyBoxOf(font).contains(segments);
    });
  }

  /// A font draws the same box for all letters it does not have. Signs that few
  /// documents use show what that box is made of.
  Set<int> _emptyBoxOf(FPDF_FONT font) =>
      _emptyBoxes.putIfAbsent(font.address, () {
        final once = <int>{};
        return {
          for (final sign in '\u0001\uE123~^¿§&%@#ЖΩ'.runes)
            if (_segments(font, sign) case final count when !once.add(count))
              count,
        };
      });

  int _segments(FPDF_FONT font, int character) {
    final path = _pdfium.FPDFFont_GetGlyphPath(font, character, 10);
    return path == nullptr ? 0 : _pdfium.FPDFGlyphPath_CountGlyphSegments(path);
  }

  FPDF_FONT _similar(FPDF_FONT font) {
    final buffer = file.arena<Char>(256);
    _pdfium.FPDFFont_GetBaseFontName(font, buffer, 256);
    final name = buffer
        .cast<Utf8>()
        .toDartString(length: _lengthOf(buffer))
        .toLowerCase();
    final flags = _pdfium.FPDFFont_GetFlags(font);
    return _appFont(
      similarFont(
        name,
        isFixed: flags & 1 != 0,
        isSerif: flags & 2 != 0,
        isItalic: flags & 64 != 0,
        weight: _pdfium.FPDFFont_GetWeight(font),
      ),
    );
  }

  static int _lengthOf(Pointer<Char> text) {
    var length = 0;
    // The name of a font may be in any encoding; only ASCII matters here.
    while (length < 255 && text[length] > 0) {
      length++;
    }
    return length;
  }

  FPDF_FONT _appFont(String name) => _appFonts.putIfAbsent(name, () {
    final bytes = File('$fontFolder/$name.ttf').readAsBytesSync();
    final data = file.arena<Uint8>(bytes.length);
    data.asTypedList(bytes.length).setAll(0, bytes);
    final font = _pdfium.FPDFText_LoadFont(
      file.document,
      data,
      bytes.length,
      FPDF_FONT_TRUETYPE,
      1,
    );
    if (font == nullptr) throw PdfFileException('No font $name');
    return font;
  });

  // --- Objects ---

  /// Makes as few objects as the places allow.
  void _draw(TextPiece piece, FPDF_FONT font, List<(int, double)> chars) {
    final hasSpace = _width(font, 0x20, 1) > 0;
    final tolerance = piece.size * 0.01;
    final parts = <({double start, StringBuffer text})>[];
    var next = double.nan;
    for (final (character, place) in chars) {
      final isSpace = character == 0x20;
      if (isSpace && !hasSpace) {
        next = double.nan;
        continue;
      }
      // Also true at the start and after a space that the font lacks.
      if (!((place - next).abs() <= tolerance)) {
        parts.add((start: place, text: StringBuffer()));
        next = place;
      }
      parts.last.text.writeCharCode(character);
      next += _advance(piece, font, character);
    }
    final old = piece.objects;
    final model = old.first;
    final index = _indexOf(model);
    final m = file.matrixOf(model);
    final size = file.fontSizeOf(model);
    final length = sqrt(m.a * m.a + m.b * m.b);
    final first = piece.chars.first.origin;
    piece.objects = [
      for (final part in parts)
        if (part.text.toString().trim().isNotEmpty)
          _pdfium.FPDFPageObj_CreateTextObj(file.document, font, size),
    ];
    var made = 0;
    for (final part in parts) {
      final text = part.text.toString();
      if (text.trim().isEmpty) continue;
      final object = piece.objects[made];
      _pdfium.FPDFText_SetText(
        object,
        text.toNativeUtf16(allocator: file.arena).cast(),
      );
      _copyLook(model, object);
      final distance = length == 0 ? 0.0 : (part.start - first) / length;
      file.setMatrix(object, (
        a: m.a,
        b: m.b,
        c: m.c,
        d: m.d,
        e: m.e + distance * m.a,
        f: m.f + distance * m.b,
      ));
      _pdfium.FPDFPage_InsertObjectAtIndex(page, object, index + made);
      made++;
    }
    old.forEach(remove);
  }

  int _indexOf(FPDF_PAGEOBJECT object) {
    final count = _pdfium.FPDFPage_CountObjects(page);
    for (var i = 0; i < count; i++) {
      if (_pdfium.FPDFPage_GetObject(page, i) == object) return i;
    }
    return count;
  }

  void _copyLook(FPDF_PAGEOBJECT from, FPDF_PAGEOBJECT to) {
    _pdfium.FPDFTextObj_SetTextRenderMode(
      to,
      _pdfium.FPDFTextObj_GetTextRenderMode(from),
    );
    final c = file.arena<UnsignedInt>(4);
    if (_pdfium.FPDFPageObj_GetFillColor(from, c, c + 1, c + 2, c + 3) != 0) {
      _pdfium.FPDFPageObj_SetFillColor(to, c[0], c[1], c[2], c[3]);
    }
    if (_pdfium.FPDFPageObj_GetStrokeColor(from, c, c + 1, c + 2, c + 3) != 0) {
      _pdfium.FPDFPageObj_SetStrokeColor(to, c[0], c[1], c[2], c[3]);
    }
    final width = file.arena<Float>();
    if (_pdfium.FPDFPageObj_GetStrokeWidth(from, width) != 0) {
      _pdfium.FPDFPageObj_SetStrokeWidth(to, width.value);
    }
  }
}

/// The font of the app that looks most like the one called [name].
String similarFont(
  String name, {
  required bool isFixed,
  required bool isSerif,
  required bool isItalic,
  required int weight,
}) {
  if (isFixed || name.contains(RegExp('mono|courier|consol|menlo'))) {
    return 'LiberationMono-Regular';
  }
  final hasSerifs =
      name.contains(
        RegExp('times|serif|georgia|cambria|garamond|roman|book|palatino|cmr'),
      ) ||
      isSerif && !name.contains(RegExp('arial|helvetica|calibri|roboto'));
  final isSans = !hasSerifs || name.contains('sans');
  final isBold = weight >= 600 || name.contains(RegExp('bold|black|heavy'));
  final isSlanted = isItalic || name.contains(RegExp('italic|oblique'));
  final style = '${isBold ? 'Bold' : ''}${isSlanted ? 'Italic' : ''}';
  return 'Liberation${isSans ? 'Sans' : 'Serif'}-'
      '${style.isEmpty ? 'Regular' : style}';
}
