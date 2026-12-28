import 'dart:ffi';
import 'dart:math';
import 'dart:typed_data';

import 'package:pdfium_dart/pdfium_dart.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../shared/pdf_file.dart';
import 'line_writer.dart';
import 'page_text.dart';
import 'pdf_line.dart';
import 'text_guard.dart';

typedef PdfSource = ({String path, String? password});

/// A page with changed text as it will be in the saved file.
typedef ChangedPage = ({
  Uint8List pixels,
  int width,
  int height,

  /// Where the changed lines are now. A line without text has no box.
  Map<int, PdfRect> boxes,
});

Future<List<PdfLine>> readPdfLines(PdfSource source, int pageNumber) =>
    _inBackground(_read, (source, pageNumber));

Future<ChangedPage> showChangedPage(
  PdfSource source, {
  required int pageNumber,
  required LineTexts texts,
  required String fontFolder,
}) => _inBackground(_show, (source, pageNumber, texts, fontFolder));

/// Writes a copy with the new [texts] of the pages, by their numbers.
Future<void> writePdfTexts(
  PdfSource source, {
  required String target,
  required Map<int, LineTexts> texts,
  required String fontFolder,
}) => _inBackground(_write, (source, target, texts, fontFolder));

Future<R> _inBackground<M, R>(R Function(M) work, M message) =>
    PdfrxEntryFunctions.instance.compute(work, message);

List<PdfLine> _read((PdfSource, int) job) {
  final (source, pageNumber) = job;
  return PdfFile.open(source.path, source.password, (file) {
    return file.onPage(pageNumber, (page) {
      final corner = file.cornerOf(page);
      return [
        for (final line in file.linesOf(page))
          PdfLine(
            id: line.id,
            text: line.text.trimRight(),
            box: line.box.translate(-corner.x, -corner.y),
            canChange: line.canChange,
          ),
      ];
    });
  });
}

ChangedPage _show((PdfSource, int, LineTexts, String) job) {
  final (source, pageNumber, texts, fontFolder) = job;
  final fragile = _fragileText(source, pageNumber);
  return PdfFile.open(source.path, source.password, (file) {
    final before = file.onPage(
      pageNumber,
      (page) => _render(file, page, longSide: _checkedSide),
    );
    final boxes = _change(file, pageNumber, texts, fragile, fontFolder);
    // Read again, so that the user sees what will be in the file.
    return file.onPage(pageNumber, (page) {
      final after = _render(file, page, longSide: _checkedSide);
      final areas = [
        for (final box in [...boxes.before, ...boxes.after.values])
          _onPicture(file, page, box, after),
      ];
      if (_hasDamage(before, after, areas)) {
        throw const PdfFileException('The rest of the page would change');
      }
      final picture = _render(file, page, longSide: _longSide);
      return (
        pixels: picture.pixels,
        width: picture.width,
        height: picture.height,
        boxes: boxes.after,
      );
    });
  });
}

void _write((PdfSource, String, Map<int, LineTexts>, String) job) {
  final (source, target, texts, fontFolder) = job;
  final fragile = {
    for (final number in texts.keys) number: _fragileText(source, number),
  };
  PdfFile.open(source.path, source.password, (file) {
    for (final MapEntry(key: number, value: lines) in texts.entries) {
      _change(file, number, lines, fragile[number]!, fontFolder);
    }
    file.saveAs(target);
  });
}

Set<int> _fragileText(PdfSource source, int pageNumber) => PdfFile.open(
  source.path,
  source.password,
  (file) => findFragileText(file, pageNumber),
);

/// Returns the boxes of the changed lines.
({List<PdfRect> before, Map<int, PdfRect> after}) _change(
  PdfFile file,
  int pageNumber,
  LineTexts texts,
  Set<int> fragile,
  String fontFolder,
) => file.onPage(pageNumber, (page) {
  final lines = file.linesOf(page);
  final writer = LineWriter(
    file,
    page,
    lines,
    fontFolder: fontFolder,
    fragile: fragile,
  );
  final corner = file.cornerOf(page);
  final before = <PdfRect>[];
  final after = <int, PdfRect>{};
  for (final line in lines) {
    final text = texts[line.id];
    if (text == null || !line.canChange) continue;
    before.add(line.box.translate(-corner.x, -corner.y));
    // The user did not see the spaces at the end.
    final end = line.text.substring(line.text.trimRight().length);
    final changed = writer.change(line, text.isEmpty ? '' : '$text$end');
    if (changed != null) {
      after[line.id] = changed.box.translate(-corner.x, -corner.y);
    }
  }
  file.commit(page);
  return (before: before, after: after);
});

// --- Pictures ---

typedef _Picture = ({Uint8List pixels, int width, int height});

/// Enough to notice a letter in another place.
const _checkedSide = 1000;

bool _hasDamage(_Picture before, _Picture after, List<Rectangle<int>> except) {
  var count = 0;
  for (var i = 0; i < before.pixels.length; i += 4) {
    if ((before.pixels[i] - after.pixels[i]).abs() < 90 &&
        (before.pixels[i + 1] - after.pixels[i + 1]).abs() < 90) {
      continue;
    }
    final at = Point(i ~/ 4 % before.width, i ~/ 4 ~/ before.width);
    if (!except.any((area) => area.containsPoint(at))) count++;
  }
  return count > 60;
}

/// A box of the page on its picture, with some room around it.
Rectangle<int> _onPicture(
  PdfFile file,
  FPDF_PAGE page,
  PdfRect box,
  _Picture picture,
) {
  final corner = file.cornerOf(page);
  final place = file.arena<Int>(2);
  Point<int> at(double x, double y) {
    file.pdfium.FPDF_PageToDevice(
      page,
      0,
      0,
      picture.width,
      picture.height,
      0,
      x + corner.x,
      y + corner.y,
      place,
      place + 1,
    );
    return Point(place[0], place[1]);
  }

  final area = Rectangle.fromPoints(
    at(box.left, box.bottom),
    at(box.right, box.top),
  );
  return Rectangle(
    area.left - 6,
    area.top - 6,
    area.width + 12,
    area.height + 12,
  );
}

/// Sharp on a phone also when the user zooms in to read.
const _longSide = 2600;

_Picture _render(PdfFile file, FPDF_PAGE page, {required int longSide}) {
  final pdfium = file.pdfium;
  final pageWidth = pdfium.FPDF_GetPageWidthF(page);
  final pageHeight = pdfium.FPDF_GetPageHeightF(page);
  final scale = longSide / max(pageWidth, pageHeight);
  final width = max(1, (pageWidth * scale).round());
  final height = max(1, (pageHeight * scale).round());
  final bitmap = pdfium.FPDFBitmap_Create(width, height, 1);
  if (bitmap == nullptr) throw const PdfFileException('No memory');
  try {
    pdfium.FPDFBitmap_FillRect(bitmap, 0, 0, width, height, 0xFFFFFFFF);
    pdfium.FPDF_RenderPageBitmap(
      bitmap,
      page,
      0,
      0,
      width,
      height,
      0,
      FPDF_ANNOT | FPDF_REVERSE_BYTE_ORDER,
    );
    final buffer = pdfium.FPDFBitmap_GetBuffer(bitmap).cast<Uint8>();
    final pixels = Uint8List.fromList(buffer.asTypedList(width * height * 4));
    return (pixels: pixels, width: width, height: height);
  } finally {
    pdfium.FPDFBitmap_Destroy(bitmap);
  }
}
