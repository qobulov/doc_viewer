import 'dart:ffi';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:pdfium_dart/pdfium_dart.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../shared/pdf_file.dart';

/// Keeps the pictures of a PDF in their own colors when its pages are dark.
class PdfPictures extends ChangeNotifier {
  PdfPictures(this.path, this.password);

  final String path;
  final String? password;

  /// Null while the page is being read.
  final _pages = <int, List<PdfRect>?>{};
  bool _isDisposed = false;

  /// For a page that is painted with inverted colors.
  void paint(Canvas canvas, Rect pageRect, PdfPage page) {
    final pictures = _pages[page.pageNumber];
    if (pictures == null) {
      if (!_pages.containsKey(page.pageNumber)) _load(page.pageNumber);
      return;
    }
    if (pictures.isEmpty) return;
    // One path, so that pictures that overlap are not inverted twice.
    final areas = Path();
    for (final picture in pictures) {
      areas.addRect(picture.toRectInDocument(page: page, pageRect: pageRect));
    }
    canvas
      ..save()
      ..clipRect(pageRect)
      ..drawPath(
        areas,
        // The difference to white inverts the colors back.
        Paint()
          ..color = const Color(0xFFFFFFFF)
          ..blendMode = BlendMode.difference,
      )
      ..restore();
  }

  Future<void> _load(int pageNumber) async {
    _pages[pageNumber] = null;
    var pictures = const <PdfRect>[];
    try {
      pictures = await readPictures(path, password, pageNumber);
    } catch (_) {
      // The page is only darker than it could be.
    }
    if (_isDisposed) return;
    _pages[pageNumber] = pictures;
    if (pictures.isNotEmpty) notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }
}

/// Where the pictures of a page are. A scanned page is no picture: it is paper
/// and gets dark like any other page.
Future<List<PdfRect>> readPictures(
  String path,
  String? password,
  int pageNumber,
) => PdfrxEntryFunctions.instance.compute(_read, (path, password, pageNumber));

List<PdfRect> _read((String, String?, int) job) {
  final (path, password, pageNumber) = job;
  return PdfFile.open(path, password, (file) {
    return file.onPage(pageNumber, (page) {
      final pdfium = file.pdfium;
      final corner = file.cornerOf(page);
      final objects = [
        for (var i = 0; i < pdfium.FPDFPage_CountObjects(page); i++)
          pdfium.FPDFPage_GetObject(page, i),
      ];
      final area =
          pdfium.FPDF_GetPageWidthF(page) * pdfium.FPDF_GetPageHeightF(page);
      return [
        for (final box in _pictures(file, objects, 0))
          if (box.width * box.height < area * 0.8 || !_isPaper(file, page))
            box.translate(-corner.x, -corner.y),
      ];
    });
  });
}

/// Whether pictures cover more than half of a page, as on a scanned one.
Future<bool> isMostlyPicture(String path, String? password, int pageNumber) =>
    PdfrxEntryFunctions.instance.compute(_isMostlyPicture, (
      path,
      password,
      pageNumber,
    ));

bool _isMostlyPicture((String, String?, int) job) {
  final (path, password, pageNumber) = job;
  return PdfFile.open(path, password, (file) {
    return file.onPage(pageNumber, (page) {
      final pdfium = file.pdfium;
      final objects = [
        for (var i = 0; i < pdfium.FPDFPage_CountObjects(page); i++)
          pdfium.FPDFPage_GetObject(page, i),
      ];
      final covered = _pictures(
        file,
        objects,
        0,
      ).fold(0.0, (sum, box) => sum + box.width * box.height);
      return covered >
          pdfium.FPDF_GetPageWidthF(page) *
              pdfium.FPDF_GetPageHeightF(page) /
              2;
    });
  });
}

/// Smaller ones are lines and dots.
const _leastSide = 12;

Iterable<PdfRect> _pictures(
  PdfFile file,
  List<FPDF_PAGEOBJECT> objects,
  int depth,
) sync* {
  final pdfium = file.pdfium;
  for (final object in objects) {
    final type = pdfium.FPDFPageObj_GetType(object);
    if (type == FPDF_PAGEOBJ_IMAGE) {
      final box = file.arena<Float>(4);
      pdfium.FPDFPageObj_GetBounds(object, box, box + 1, box + 2, box + 3);
      final width = box[2] - box[0];
      final height = box[3] - box[1];
      if (width >= _leastSide && height >= _leastSide) {
        yield PdfRect(box[0], box[3], box[2], box[1]);
      }
    } else if (type == FPDF_PAGEOBJ_FORM && depth < 6) {
      final matrix = file.arena<FS_MATRIX>();
      pdfium.FPDFPageObj_GetMatrix(object, matrix);
      final inside = [
        for (var i = 0; i < pdfium.FPDFFormObj_CountObjects(object); i++)
          pdfium.FPDFFormObj_GetObject(object, i),
      ];
      for (final box in _pictures(file, inside, depth + 1)) {
        yield _moved(box, matrix.ref);
      }
    }
  }
}

PdfRect _moved(PdfRect box, FS_MATRIX m) {
  final xs = <double>[];
  final ys = <double>[];
  for (final x in [box.left, box.right]) {
    for (final y in [box.bottom, box.top]) {
      xs.add(m.a * x + m.c * y + m.e);
      ys.add(m.b * x + m.d * y + m.f);
    }
  }
  return PdfRect(
    xs.reduce(min),
    ys.reduce(max),
    xs.reduce(max),
    ys.reduce(min),
  );
}

/// Whether most of the page is light, like paper.
bool _isPaper(PdfFile file, FPDF_PAGE page) {
  const side = 48;
  final pdfium = file.pdfium;
  final bitmap = pdfium.FPDFBitmap_Create(side, side, 1);
  if (bitmap == nullptr) return true;
  try {
    pdfium.FPDFBitmap_FillRect(bitmap, 0, 0, side, side, 0xFFFFFFFF);
    pdfium.FPDF_RenderPageBitmap(bitmap, page, 0, 0, side, side, 0, 0);
    final pixels = pdfium.FPDFBitmap_GetBuffer(bitmap)
        .cast<Uint8>()
        .asTypedList(side * side * 4);
    var light = 0;
    for (var i = 0; i < pixels.length; i += 4) {
      if (min(pixels[i], min(pixels[i + 1], pixels[i + 2])) > 170) light++;
    }
    return light > side * side * 0.6;
  } finally {
    pdfium.FPDFBitmap_Destroy(bitmap);
  }
}
