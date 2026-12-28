import 'package:pdfrx/pdfrx.dart';

/// A line of text on a page of a PDF, or one cell of a table.
class PdfLine {
  const PdfLine({
    required this.id,
    required this.text,
    required this.box,
    required this.canChange,
  });

  /// The place among the lines of the page.
  final int id;
  final String text;

  /// In the coordinates of the page as pdfrx gives them.
  final PdfRect box;

  /// False for the invisible text behind a scanned page, for example.
  final bool canChange;
}

/// The new texts of one page, by [PdfLine.id].
typedef LineTexts = Map<int, String>;
