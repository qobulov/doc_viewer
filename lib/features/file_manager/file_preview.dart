import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';

import '../book/book.dart';
import '../markdown/markdown_reader.dart';
import '../markdown/markdown_view.dart';
import '../office/docx_view.dart';
import '../office/office_readers.dart';
import '../office/pptx_view.dart';
import '../office/xlsx/xlsx_view.dart';
import '../viewer/compiled_xml.dart';
import '../viewer/text_lines.dart';
import 'file_icon.dart';
import 'local_file.dart';

/// The top of the first page of a document. The icon stands in until it is
/// read, and for a file that is protected, damaged or too large for this.
class FilePreview extends StatefulWidget {
  const FilePreview({super.key, required this.file});

  final LocalFile file;

  @override
  State<FilePreview> createState() => _FilePreviewState();
}

class _FilePreviewState extends State<FilePreview> {
  static const _maxOfficeBytes = 8 * 1024 * 1024;
  static const _maxBookBytes = 60 * 1024 * 1024;
  static const _textBytes = 4 * 1024;

  /// The page is laid out in this size and made smaller.
  static const _page = Size(480, 300);

  /// Of pictures, which must stay sharp in the largest card.
  static const _pixels = Size(800, 600);

  Widget? _picture;
  ui.Image? _pdfPage;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(FilePreview old) {
    super.didUpdateWidget(old);
    if (old.file.path != widget.file.path) _load();
  }

  @override
  void dispose() {
    _pdfPage?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final file = widget.file;
    Widget? picture;
    try {
      if (await File(file.path).exists()) picture = await _read(file);
    } catch (_) {
      // The icon is enough.
    }
    if (!mounted || file.path != widget.file.path) return;
    setState(() => _picture = picture);
  }

  Future<Widget?> _read(LocalFile file) async => switch (file.category) {
    FileCategory.pdf => await _pdf(file),
    FileCategory.office when file.size <= _maxOfficeBytes => await _office(
      file,
    ),
    FileCategory.books when file.size <= _maxBookBytes => await _cover(file),
    FileCategory.text || FileCategory.code => await _text(file),
    _ => null,
  };

  Future<Widget?> _pdf(LocalFile file) async {
    await pdfrxFlutterInitialize();
    final document = await PdfDocument.openFile(
      file.path,
      useProgressiveLoading: true,
    );
    try {
      final page = document.pages.first;
      final height = _pixels.width * page.height / page.width;
      final rendered = await page.render(
        width: _pixels.width.round(),
        height: height.clamp(1, _pixels.height).round(),
        fullWidth: _pixels.width,
        fullHeight: height,
        backgroundColor: 0xFFFFFFFF,
      );
      if (rendered == null) return null;
      final image = await rendered.createImage();
      rendered.dispose();
      if (!mounted) {
        image.dispose();
        return null;
      }
      _pdfPage?.dispose();
      _pdfPage = image;
      return RawImage(
        image: image,
        fit: BoxFit.cover,
        alignment: Alignment.topCenter,
      );
    } finally {
      await document.dispose();
    }
  }

  Future<Widget?> _office(LocalFile file) async {
    final type = file.extension;
    if (sheetReaders[type] case final read?) {
      return _small(XlsxView(workbook: await read(file.path)));
    }
    if (slideReaders[type] case final read?) {
      return _small(slidePicture((await read(file.path)).first));
    }
    final blocks = await textReaders[type]!(file.path);
    return _small(DocxView(blocks: blocks.take(20).toList()));
  }

  Future<Widget?> _cover(LocalFile file) async {
    final cover = await readCover(file.path);
    return cover == null
        ? null
        : Image.memory(
            cover,
            fit: BoxFit.cover,
            alignment: Alignment.topCenter,
            cacheWidth: _pixels.width.round(),
            errorBuilder: (_, _, _) => _icon,
          );
  }

  Future<Widget?> _text(LocalFile file) async {
    final open = await File(file.path).open();
    var bytes = await open.read(_textBytes);
    await open.close();
    if (isCompiledXml(bytes)) return null;
    // A letter may be cut in the middle at the end.
    final end = bytes.lastIndexOf(0x0A);
    if (bytes.length == _textBytes && end > 0) bytes = bytes.sublist(0, end);
    final lines = const LineSplitter().convert(decodeText(bytes));
    if (file.isMarkdown) {
      final blocks = await readMarkdown(lines);
      return _small(MarkdownView(blocks: blocks, start: 0, onLink: (_) {}));
    }
    return _small(
      Padding(
        padding: const EdgeInsets.all(20),
        child: Text(
          lines.take(16).join('\n'),
          softWrap: file.category == FileCategory.text,
          overflow: TextOverflow.clip,
          textScaler: TextScaler.noScaling,
          style: TextStyle(
            fontSize: 18,
            height: 1.5,
            fontFamily: file.category == FileCategory.code ? 'monospace' : null,
          ),
        ),
      ),
    );
  }

  static Widget _small(Widget page) => FittedBox(
    fit: BoxFit.cover,
    alignment: Alignment.topCenter,
    clipBehavior: Clip.hardEdge,
    child: SizedBox.fromSize(size: _page, child: page),
  );

  Widget get _icon => Center(
    child: FileIcon(name: widget.file.name, path: widget.file.path, size: 64),
  );

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: ExcludeFocus(
      child: IgnorePointer(
        child: RepaintBoundary(
          child: SizedBox.expand(child: _picture ?? _icon),
        ),
      ),
    ),
  );
}
