import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image/image.dart' as pictures;

import '../../l10n/l10n.dart';
import '../../shared/device_picture.dart';
import '../file_manager/local_file.dart';
import '../found_text/picture_reader.dart';
import '../found_text/picture_text.dart';
import '../found_text/picture_text_bar.dart';
import '../found_text/picture_view.dart';
import 'viewer_message.dart';
import 'viewer_scaffold.dart';

/// Sharp enough to zoom in, and a photo of any size takes at most 64 MB.
const _maxPixelsPerSide = 4096;

/// TIFF, PSD and TGA as PNG.
Future<Uint8List> _toPng(String path) => Isolate.run(() async {
  final image = pictures.decodeImage(await File(path).readAsBytes());
  if (image == null) throw const FormatException('Not a known picture');
  final shown = image.width > _maxPixelsPerSide
      ? pictures.copyResize(image, width: _maxPixelsPerSide)
      : image;
  return pictures.encodePng(shown, level: 1);
});

class ImageViewer extends StatefulWidget {
  const ImageViewer({super.key, required this.file});

  final LocalFile file;

  @override
  State<ImageViewer> createState() => _ImageViewerState();
}

class _ImageViewerState extends State<ImageViewer> {
  final _reader = PictureReader();

  @override
  void dispose() {
    _reader.dispose();
    super.dispose();
  }

  late final _converted = convertedImages.contains(widget.file.extension)
      ? _toPng(widget.file.path)
      : null;

  Future<Uint8List> _bytes() async =>
      File(await fittingPicture(widget.file.path)).readAsBytes();

  Future<void> _readText() =>
      _reader.read(context, () async => grayOf(await (_converted ?? _bytes())));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _reader,
    builder: (context, body) => ViewerScaffold(
      file: widget.file,
      actions: [
        if (PictureText.isAvailable)
          IconButton(
            tooltip: context.l10n.getText,
            onPressed: _readText,
            icon: const Icon(Icons.document_scanner_rounded),
          ),
      ],
      modeBar: !_reader.isOn
          ? null
          : PictureTextBar(
              reader: _reader,
              name: widget.file.baseName,
              onClose: _reader.close,
            ),
      onCloseMode: _reader.close,
      body: body!,
    ),
    child: _converted == null
        ? _picture(DevicePicture(widget.file.path))
        : FutureBuilder(
            future: _converted,
            builder: (context, state) => switch (state) {
              AsyncSnapshot(:final data?) => _picture(MemoryImage(data)),
              AsyncSnapshot(hasError: true) => _failure,
              _ => const Center(child: CircularProgressIndicator()),
            },
          ),
  );

  Widget get _failure => ViewerMessage(
    title: context.l10n.cannotShowImage,
    detail: context.l10n.maybeDamaged,
  );

  Widget _picture(ImageProvider image) => PictureView(
    reader: _reader,
    onLongPress: PictureText.isAvailable ? _readText : null,
    picture: Image(
      image: ResizeImage(
        image,
        width: _maxPixelsPerSide,
        height: _maxPixelsPerSide,
        policy: ResizeImagePolicy.fit,
      ),
      fit: BoxFit.contain,
      frameBuilder: (_, image, frame, _) => frame == null
          ? const Center(child: CircularProgressIndicator())
          : image,
      errorBuilder: (_, _, _) => _failure,
    ),
  );
}
