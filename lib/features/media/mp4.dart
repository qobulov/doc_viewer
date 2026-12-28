import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

/// The copy that [make] writes, or null when it has none to make. The caller
/// deletes it.
Future<File?> filmCopy(
  String path,
  bool Function(String path, String copy) make,
) async {
  try {
    final folder = await _folder;
    // iOS wants to see the ending.
    final copy = '${folder.path}/${_next++}.mp4';
    return await Isolate.run(() => make(path, copy)) ? File(copy) : null;
  } catch (_) {
    // The player says what is wrong with a damaged one.
    return null;
  }
}

/// Emptied before the first film since the app started.
final Future<Directory> _folder = () async {
  final folder = Directory('${(await getTemporaryDirectory()).path}/films');
  if (await folder.exists()) await folder.delete(recursive: true);
  return folder.create(recursive: true);
}();
int _next = 0;

const _maxMoov = 64 << 20;

/// The part that tells what is where and when, at the start or at the end of the
/// file. Its content begins at `start`.
({int start, Mp4Box box})? findMoov(RandomAccessFile file) {
  final end = file.lengthSync();
  for (var at = 0; at + 16 <= end;) {
    file.setPositionSync(at);
    final head = ByteData.sublistView(file.readSync(16));
    final (size, headSize) = switch (head.getUint32(0)) {
      0 => (end - at, 8),
      1 => (head.getUint64(8), 16),
      final size => (size, 8),
    };
    final type = String.fromCharCodes(head.buffer.asUint8List(4, 4));
    if (at == 0 && type != 'ftyp' || size < headSize) return null;
    if (type == 'moov') {
      if (size > _maxMoov || at + size > end) return null;
      file.setPositionSync(at + headSize);
      final bytes = file.readSync(size - headSize);
      return (
        start: at + headSize,
        box: Mp4Box('moov', bytes, 0, bytes.length),
      );
    }
    at += size;
  }
  return null;
}

/// A part of an MP4 file, which can have others inside.
class Mp4Box {
  Mp4Box(this.type, Uint8List bytes, int start, int end)
    : bytes = Uint8List.sublistView(bytes, start, end);

  final String type;

  /// Without the size and the type.
  final Uint8List bytes;
  late final data = ByteData.sublistView(bytes);

  int get version => bytes[0];

  /// The boxes inside, which begin at [from].
  Iterable<Mp4Box> inside({int from = 0}) sync* {
    for (var at = from; at + 8 <= bytes.length;) {
      final size = data.getUint32(at);
      if (size < 8 || at + size > bytes.length) return;
      final type = String.fromCharCodes(bytes, at + 4, at + 8);
      yield Mp4Box(type, bytes, at + 8, at + size);
      at += size;
    }
  }

  Iterable<Mp4Box> all(String type, {int from = 0}) =>
      inside(from: from).where((box) => box.type == type);

  Mp4Box? one(String path, {int from = 0}) {
    Mp4Box? box = this;
    for (final type in path.split('/')) {
      box = box!.all(type, from: from).firstOrNull;
      if (box == null) return null;
    }
    return box;
  }
}
