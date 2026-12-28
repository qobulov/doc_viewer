import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';

import 'picture_reader.dart';
import 'picture_text.dart';
import 'picture_text_bar.dart';
import 'picture_view.dart';

/// Opens [page] of a PDF as a picture on which text can be selected. [name] is
/// the name of the document without its ending.
Future<void> showScannedPage(
  BuildContext context, {
  required String name,
  required PdfPage page,
}) => Navigator.push(
  context,
  MaterialPageRoute<void>(
    builder: (_) => _ScannedPage(name: name, page: page),
  ),
);

class _ScannedPage extends StatefulWidget {
  const _ScannedPage({required this.name, required this.page});

  final String name;
  final PdfPage page;

  @override
  State<_ScannedPage> createState() => _ScannedPageState();
}

class _ScannedPageState extends State<_ScannedPage> {
  final _reader = PictureReader();

  /// Null until the page is drawn.
  ui.Image? _picture;

  @override
  void initState() {
    super.initState();
    // The reader tells its result in the language of the app.
    WidgetsBinding.instance.addPostFrameCallback((_) => _read());
  }

  @override
  void dispose() {
    _reader.dispose();
    _picture?.dispose();
    super.dispose();
  }

  Future<void> _read() async {
    if (!mounted) return;
    final hasText = await _reader.read(context, _draw);
    if (hasText || !mounted) return;
    // The user may be leaving already; a second pop would close the PDF.
    if (ModalRoute.of(context)!.isCurrent) Navigator.pop(context);
  }

  Future<GrayPicture> _draw() async {
    const dotsPerPoint = 300 / 72;
    final page = widget.page;
    final pixels = page.width * page.height * dotsPerPoint * dotsPerPoint;
    final scale = pixels > maxTextPixels
        ? dotsPerPoint * scaleFor(pixels.round())
        : dotsPerPoint;
    final drawn = (await page.render(
      fullWidth: page.width * scale,
      fullHeight: page.height * scale,
      backgroundColor: 0xFFFFFFFF,
    ))!;
    try {
      final picture = await drawn.createImage();
      if (!mounted) {
        picture.dispose();
        throw StateError('The page is closed');
      }
      setState(() => _picture = picture);
      return (
        pixels: await toGray(drawn.pixels, red: 2),
        width: drawn.width,
        height: drawn.height,
      );
    } finally {
      drawn.dispose();
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _reader,
    builder: (context, body) => Scaffold(
      appBar: PictureTextBar(
        reader: _reader,
        name: widget.name,
        onClose: () => Navigator.pop(context),
      ),
      body: body,
    ),
    child: _picture == null
        ? const SizedBox.expand()
        : PictureView(
            reader: _reader,
            picture: RawImage(
              image: _picture,
              fit: BoxFit.contain,
              filterQuality: FilterQuality.medium,
            ),
          ),
  );
}
