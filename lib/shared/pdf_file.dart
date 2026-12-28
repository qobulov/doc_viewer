import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:pdfium_dart/pdfium_dart.dart';
import 'package:pdfrx/pdfrx.dart' show PdfPoint, PdfrxEntryFunctions;

class PdfFileException implements Exception {
  const PdfFileException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Whether the PDF has an electronic signature.
Future<bool> isSignedPdf(String path, String? password) =>
    PdfrxEntryFunctions.instance.compute(_isSigned, (path, password));

bool _isSigned((String, String?) pdf) => PdfFile.open(
  pdf.$1,
  pdf.$2,
  (file) => file.pdfium.FPDF_GetSignatureCount(file.document) > 0,
);

/// A PDF opened with PDFium itself, for what pdfrx cannot do. Only for the
/// isolate of pdfrx: PDFium allows one call at a time.
class PdfFile {
  PdfFile._(this.pdfium, this.arena, this.document);

  static T open<T>(
    String path,
    String? password,
    T Function(PdfFile file) use,
  ) => using((arena) {
    final pdfium = getPdfium();
    final document = pdfium.FPDF_LoadDocument(
      path.toNativeUtf8(allocator: arena).cast(),
      password?.toNativeUtf8(allocator: arena).cast() ?? nullptr,
    );
    if (document == nullptr) {
      throw const PdfFileException('The PDF cannot be opened');
    }
    try {
      return use(PdfFile._(pdfium, arena, document));
    } finally {
      pdfium.FPDF_CloseDocument(document);
    }
  });

  final PDFium pdfium;
  final Arena arena;
  final FPDF_DOCUMENT document;

  T onPage<T>(int pageNumber, T Function(FPDF_PAGE page) use) {
    final page = pdfium.FPDF_LoadPage(document, pageNumber - 1);
    if (page == nullptr) {
      throw PdfFileException('Page $pageNumber cannot be opened');
    }
    try {
      return use(page);
    } finally {
      pdfium.FPDF_ClosePage(page);
    }
  }

  /// pdfrx counts from this corner of the visible part of the page.
  PdfPoint cornerOf(FPDF_PAGE page) {
    final box = arena<FS_RECTF>();
    pdfium.FPDF_GetPageBoundingBox(page, box);
    return PdfPoint(box.ref.left, box.ref.bottom);
  }

  /// Makes the changed objects of the page a part of the document.
  void commit(FPDF_PAGE page) {
    if (pdfium.FPDFPage_GenerateContent(page) == 0) {
      throw const PdfFileException('The page cannot be changed');
    }
  }

  /// The copy keeps the password.
  void saveAs(String path) {
    final file = File(path).openSync(mode: FileMode.write);
    Object? writeError;
    int write(Pointer<FPDF_FILEWRITE> _, Pointer<Void> data, int size) {
      try {
        file.writeFromSync(data.cast<Uint8>().asTypedList(size));
        return 1;
      } catch (error) {
        writeError = error; // An exception cannot pass through native code.
        return 0;
      }
    }

    final callback =
        NativeCallable<
          Int Function(Pointer<FPDF_FILEWRITE>, Pointer<Void>, UnsignedLong)
        >.isolateLocal(write, exceptionalReturn: 0);
    try {
      final writer = arena<FPDF_FILEWRITE>();
      writer.ref.version = 1;
      writer.ref.WriteBlock = callback.nativeFunction;
      // An incremental save of PDFium writes the whole content twice.
      final saved = pdfium.FPDF_SaveAsCopy(
        document,
        writer,
        FPDF_NO_INCREMENTAL,
      );
      if (saved == 0) {
        throw PdfFileException('Not saved: ${writeError ?? ''}');
      }
    } finally {
      callback.close();
      file.closeSync();
    }
  }
}
