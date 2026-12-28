import 'package:ffi/ffi.dart';
import 'package:pdfium_dart/pdfium_dart.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../shared/pdf_file.dart';

/// A line or a filled shape to add to a page.
class PdfPath {
  const PdfPath({
    required this.pageNumber,
    required this.points,
    required this.color,
    this.lineWidth,
    this.isHighlight = false,
  });

  final int pageNumber;

  /// In the coordinates of the page as pdfrx gives them.
  final List<PdfPoint> points;

  /// ARGB.
  final int color;

  /// Null for a filled shape.
  final double? lineWidth;

  /// The text under it stays readable.
  final bool isHighlight;
}

/// Writes a copy of [source] with [paths] to [target].
///
/// The paths become part of the page and not annotations, so every program
/// shows and prints them. The copy keeps the password.
Future<void> writePathsToPdf({
  required String source,
  required String target,
  required List<PdfPath> paths,
  String? password,
}) => PdfrxEntryFunctions.instance.compute(_write, (
  source: source,
  target: target,
  paths: paths,
  password: password,
));

typedef _Job = ({
  String source,
  String target,
  List<PdfPath> paths,
  String? password,
});

void _write(_Job job) => PdfFile.open(job.source, job.password, (file) {
  final pages = <int, List<PdfPath>>{};
  for (final path in job.paths) {
    pages.putIfAbsent(path.pageNumber, () => []).add(path);
  }
  for (final MapEntry(key: number, value: paths) in pages.entries) {
    file.onPage(number, (page) {
      final corner = file.cornerOf(page);
      for (final path in paths) {
        final object = _pathObject(file.pdfium, file.arena, path, corner);
        file.pdfium.FPDFPage_InsertObject(page, object);
      }
      file.commit(page);
    });
  }
  file.saveAs(job.target);
});

FPDF_PAGEOBJECT _pathObject(
  PDFium pdfium,
  Arena arena,
  PdfPath path,
  PdfPoint corner,
) {
  final points = [
    for (final point in path.points) point.translate(corner.x, corner.y),
  ];
  final object = pdfium.FPDFPageObj_CreateNewPath(points[0].x, points[0].y);
  for (final point in points.skip(1)) {
    pdfium.FPDFPath_LineTo(object, point.x, point.y);
  }
  final alpha = path.color >> 24 & 0xFF;
  final red = path.color >> 16 & 0xFF;
  final green = path.color >> 8 & 0xFF;
  final blue = path.color & 0xFF;
  final lineWidth = path.lineWidth;
  if (lineWidth == null) {
    pdfium.FPDFPageObj_SetFillColor(object, red, green, blue, alpha);
    pdfium.FPDFPath_SetDrawMode(object, FPDF_FILLMODE_WINDING, 0);
  } else {
    pdfium.FPDFPageObj_SetStrokeColor(object, red, green, blue, alpha);
    pdfium.FPDFPageObj_SetStrokeWidth(object, lineWidth);
    pdfium.FPDFPageObj_SetLineCap(object, FPDF_LINECAP_ROUND);
    pdfium.FPDFPageObj_SetLineJoin(object, FPDF_LINEJOIN_ROUND);
    pdfium.FPDFPath_SetDrawMode(object, FPDF_FILLMODE_NONE, 1);
  }
  if (path.isHighlight) {
    final multiply = 'Multiply'.toNativeUtf8(allocator: arena);
    pdfium.FPDFPageObj_SetBlendMode(object, multiply.cast());
  }
  return object;
}
