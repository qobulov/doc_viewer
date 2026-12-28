import 'package:pdfrx/pdfrx.dart';

import '../viewer/pdf_pictures.dart';

/// More than this is no stamp of a scanner app but the text of the page itself,
/// for example of a brochure with a picture behind it.
const _realText = 200;

/// Null for a scanned page, even if it has a few words of its own.
Future<String?> textOfPage(
  PdfPage page, {
  required String path,
  required String? password,
}) async {
  final raw = (await page.loadText())?.fullText ?? '';
  final text = raw.replaceAll('\r\n', '\n').trim();
  if (text.length >= _realText) return text;
  final isScan = await isMostlyPicture(path, password, page.pageNumber);
  return isScan || text.isEmpty ? null : text;
}
