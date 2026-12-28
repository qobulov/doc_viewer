import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';

import '../../shared/platform.dart';
import 'picture_words.dart';

/// One byte for each pixel.
typedef GrayPicture = ({Uint8List pixels, int width, int height});

/// About a page of paper with 300 dots per inch.
const maxTextPixels = 8000000;

/// Letters of smaller pictures are too small to be read.
const _minPixels = 250000;

/// Reads the text of pictures on the Android side, without the network.
abstract final class PictureText {
  static const _channel = MethodChannel('doc_viewer/text');

  /// The reader is not in the iOS app yet.
  static bool get isAvailable => !isIos;

  /// What is found in a photo without any text.
  static const _nothing = 40;
  static const _sure = 75;

  /// Null when there is no text in it.
  static Future<PictureWords?> read(GrayPicture picture) async {
    final found = await _channel.invokeMapMethod<String, Object?>('read', {
      'pixels': picture.pixels,
      'width': picture.width,
      'height': picture.height,
    });
    final confidence = found!['confidence']! as int;
    final texts = (found['texts']! as List).cast<String>();
    if (confidence < _nothing || texts.isEmpty) return null;
    final places = found['places']! as Int32List;
    return PictureWords(
      [for (final (i, text) in texts.indexed) _letter(text, places, i * 8)],
      picture: Size(picture.width.toDouble(), picture.height.toDouble()),
      page: Size(
        (found['width']! as int).toDouble(),
        (found['height']! as int).toDouble(),
      ),
      angle: found['angle']! as double,
      isUnsure: confidence < _sure,
    );
  }

  static Letter _letter(String text, Int32List places, int at) => (
    text: text,
    box: Rect.fromLTRB(
      places[at].toDouble(),
      places[at + 1].toDouble(),
      places[at + 2].toDouble(),
      places[at + 3].toDouble(),
    ),
    word: places[at + 4],
    line: places[at + 5],
    paragraph: places[at + 6],
    isSideways: places[at + 7] == 1,
  );

  static Future<void> stop() => _channel.invokeMethod('stop');
}

/// The picture as it is shown, also when the camera was held sideways.
Future<GrayPicture> grayOf(Uint8List file) async {
  final codec = await ui.instantiateImageCodecWithSize(
    await ui.ImmutableBuffer.fromUint8List(file),
    getTargetSize: (width, height) {
      final scale = scaleFor(width * height);
      return ui.TargetImageSize(
        width: max(1, (width * scale).round()),
        height: max(1, (height * scale).round()),
      );
    },
  );
  try {
    final image = (await codec.getNextFrame()).image;
    try {
      final data = await image.toByteData();
      return (
        pixels: await toGray(data!.buffer.asUint8List(), red: 0),
        width: image.width,
        height: image.height,
      );
    } finally {
      image.dispose();
    }
  } finally {
    codec.dispose();
  }
}

double scaleFor(int pixels) {
  if (pixels > maxTextPixels) return sqrt(maxTextPixels / pixels);
  return pixels < _minPixels ? 2 : 1;
}

/// [red] is the place of red among the four bytes of a pixel. What can be seen
/// through is white.
Future<Uint8List> toGray(Uint8List colors, {required int red}) =>
    Isolate.run(() {
      final gray = Uint8List(colors.length ~/ 4);
      for (var i = 0, at = 0; i < gray.length; i++, at += 4) {
        final light =
            (colors[at + red] * 77 +
                colors[at + 1] * 151 +
                colors[at + 2 - red] * 28) >>
            8;
        gray[i] = min(255, light + 255 - colors[at + 3]);
      }
      return gray;
    });
