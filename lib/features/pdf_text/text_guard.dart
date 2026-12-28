import 'dart:ffi';

import 'package:pdfium_dart/pdfium_dart.dart';

import '../../shared/pdf_file.dart';
import 'page_text.dart';

/// PDFium writes a changed page anew and forgets the extra space between
/// letters and words. Finds the objects that would look different, by their
/// places in the page. The [file] is of no use afterwards.
Set<int> findFragileText(PdfFile file, int pageNumber) {
  final before = file.onPage(pageNumber, (page) {
    final places = _places(file, page);
    for (final address in file.objectsOf(page).keys) {
      final object = FPDF_PAGEOBJECT.fromAddress(address);
      if (file.pdfium.FPDFPageObj_GetType(object) != FPDF_PAGEOBJ_TEXT) {
        continue;
      }
      // To write it again, as it is.
      file.setMatrix(object, file.matrixOf(object));
    }
    file.commit(page);
    return places;
  });
  final after = file.onPage(pageNumber, (page) => _places(file, page));
  if (before.length != after.length) {
    throw const PdfFileException('The text of the page would change');
  }
  final fragile = <int>{};
  for (final (index, (object, origins)) in before.indexed) {
    final (_, others) = after[index];
    if (origins.length != others.length) {
      fragile.add(object);
      continue;
    }
    for (var i = 0; i < origins.length; i++) {
      if ((origins[i] - others[i]).abs() > 0.15) fragile.add(object);
    }
  }
  return fragile;
}

/// Where the characters of every object are.
List<(int, List<double>)> _places(PdfFile file, FPDF_PAGE page) {
  final pdfium = file.pdfium;
  final indexes = file.objectsOf(page);
  final result = <int, List<double>>{};
  final text = pdfium.FPDFText_LoadPage(page);
  final x = file.arena<Double>(2);
  for (var i = 0; i < pdfium.FPDFText_CountChars(text); i++) {
    final object = pdfium.FPDFText_GetTextObject(text, i);
    final index = indexes[object.address];
    if (index == null || pdfium.FPDFText_IsGenerated(text, i) > 0) continue;
    pdfium.FPDFText_GetCharOrigin(text, i, x, x + 1);
    result.putIfAbsent(index, () => []).addAll([x[0], x[1]]);
  }
  pdfium.FPDFText_ClosePage(text);
  final order = result.keys.toList()..sort();
  return [for (final index in order) (index, result[index]!)];
}
