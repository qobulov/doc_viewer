import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

const _channel = MethodChannel('doc_viewer/picture');

/// The path of a smaller copy of a picture that would fill the memory, or the
/// same [path]. A PNG of 70 KB can have 24000 × 24000 pixels, and Flutter
/// unpacks all of them even for a small icon.
Future<String> fittingPicture(String path) async {
  try {
    return await _channel.invokeMethod<String>('shrink', path) ?? path;
  } on MissingPluginException {
    return path; // In tests.
  }
}

/// A picture file of any size.
class DevicePicture extends ImageProvider<DevicePicture> {
  const DevicePicture(this.path);

  final String path;

  @override
  Future<DevicePicture> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
    DevicePicture key,
    ImageDecoderCallback decode,
  ) => MultiFrameImageStreamCompleter(
    codec: _codec(decode),
    scale: 1,
    debugLabel: path,
  );

  Future<ui.Codec> _codec(ImageDecoderCallback decode) async =>
      decode(await ui.ImmutableBuffer.fromFilePath(await fittingPicture(path)));

  @override
  bool operator ==(Object other) =>
      other is DevicePicture && other.path == path;

  @override
  int get hashCode => path.hashCode;
}
