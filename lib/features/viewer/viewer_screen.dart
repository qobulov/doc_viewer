import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../shared/platform.dart';
import '../archive/archive_viewer.dart';
import '../book/book_viewer.dart';
import '../certificate/certificate_viewer.dart';
import '../file_manager/local_file.dart';
import '../file_manager/recent_files.dart';
import '../media/media_viewer.dart';
import '../office/docx_reader.dart';
import '../office/docx_view.dart';
import '../office/office_readers.dart';
import '../office/office_viewer.dart';
import '../office/paragraph_text.dart';
import '../office/pptx_reader.dart';
import '../office/pptx_view.dart';
import '../office/protected_office_viewer.dart';
import '../office/xlsx/xlsx_reader.dart';
import '../office/xlsx/xlsx_view.dart';
import '../office/xlsx/xlsx_writer.dart';
import 'bytes_viewer.dart';
import 'font_viewer.dart';
import 'image_viewer.dart';
import 'pdf_document_viewer.dart';
import 'text_lines.dart';
import 'text_viewer.dart';
import 'viewer_message.dart';
import 'viewer_scaffold.dart';

/// Picks the viewer for a file. A new format needs a case here and its widget.
class ViewerScreen extends StatelessWidget {
  const ViewerScreen({super.key, required this.file, required this.recent});

  final LocalFile file;
  final RecentFiles recent;

  @override
  Widget build(BuildContext context) => _isEmpty
      ? ViewerScaffold(
          file: file,
          hasFullScreen: false,
          body: ViewerMessage(
            title: context.l10n.fileEmpty,
            detail: context.l10n.fileEmptyDetail,
          ),
        )
      : _viewer;

  /// An empty text can be written into. Without a path the file is only named.
  bool get _isEmpty =>
      file.size == 0 &&
      file.path.isNotEmpty &&
      file.category != FileCategory.text &&
      file.category != FileCategory.code;

  Widget get _viewer => switch (file.category) {
    FileCategory.pdf => PdfDocumentViewer(file: file, recent: recent),
    FileCategory.images => ImageViewer(file: file),
    FileCategory.video || FileCategory.audio => MediaViewer(file: file),
    FileCategory.books => BookViewer(
      file: file,
      onChapter: (chapter) => recent.savePage(file, chapter),
    ),
    FileCategory.fonts => FontViewer(file: file),
    FileCategory.text ||
    FileCategory.code => TextViewer(file: file, recent: recent),
    FileCategory.office => ProtectedOfficeViewer(file: file, show: _office),
    // The reader is not in the iOS app yet.
    FileCategory.archives when isIos => ViewerScaffold(
      file: file,
      hasFullScreen: false,
      body: Builder(
        builder: (context) => ViewerMessage(
          title: context.l10n.archivesNotYet,
          detail: context.l10n.archivesNotYetDetail,
        ),
      ),
    ),
    FileCategory.archives => ArchiveViewer(
      file: file,
      openFile: (context, inner) => Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => ViewerScreen(file: inner, recent: recent),
        ),
      ),
    ),
    FileCategory.certificates => CertificateViewer(file: file),
    FileCategory.other when !file.isOriginal && isTextFile(file.path) =>
      TextViewer(file: file, recent: recent),
    FileCategory.other => BytesViewer(file: file),
  };

  /// An unlocked copy is read in place of the protected file.
  Widget _office({String? unlocked}) {
    final type = file.extension;
    if (sheetReaders[type] case final read?) {
      return OfficeViewer(
        file: file,
        recent: recent,
        hint: (l10n) => l10n.tapCellHint,
        read: (path) => read(unlocked ?? path),
        write: read == readXlsx && unlocked == null ? writeXlsx : null,
        find: findInXlsx,
        show: (workbook, editing, search) =>
            XlsxView(workbook: workbook, editing: editing, search: search),
      );
    }
    if (slideReaders[type] case final read?) {
      return OfficeViewer(
        file: file,
        recent: recent,
        hint: _textHint,
        read: (path) => read(unlocked ?? path),
        write: read == readPptx && unlocked == null ? writeParagraphs : null,
        find: findInPptx,
        show: (slides, editing, search) =>
            PptxView(slides: slides, editing: editing, search: search),
      );
    }
    final read = textReaders[type]!;
    return OfficeViewer(
      file: file,
      recent: recent,
      hint: _textHint,
      read: (path) => read(unlocked ?? path),
      write: read == readDocx && unlocked == null ? writeParagraphs : null,
      find: findInDocx,
      show: (blocks, editing, search) =>
          DocxView(blocks: blocks, editing: editing, search: search),
    );
  }

  static String _textHint(AppLocalizations l10n) => l10n.tapTextHint;
}
