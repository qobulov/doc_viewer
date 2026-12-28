import 'dart:io';
import 'dart:typed_data';

import 'mp4.dart';

/// Some devices refuse large films of 60 pictures a second. Many such films have
/// pictures that no other one is built on, so they can be left out without
/// making the film anew: it then has about 30 a second, each as good as before.
///
/// Gives such a copy, or null for a film that cannot be made lighter.
/// The caller deletes the copy.
Future<File?> lighterFilm(String path) => filmCopy(path, lightenFilm);

/// Writes the lighter film to [copy]; false when it cannot be made lighter.
bool lightenFilm(String path, String copy) {
  final file = File(path).openSync();
  final ({int start, Mp4Box box})? moov;
  final Uint8List? lighter;
  try {
    moov = findMoov(file);
    lighter = moov == null ? null : _lighten(moov.box, file);
  } finally {
    file.closeSync();
  }
  if (moov == null || lighter == null) return false;
  final target = File(path).copySync(copy).openSync(mode: FileMode.append);
  try {
    // The pictures stay where they are; only the list of them is a new one.
    target
      ..writeFromSync(lighter)
      ..setPositionSync(moov.start - 4)
      ..writeFromSync('free'.codeUnits);
  } finally {
    target.closeSync();
  }
  return true;
}

/// The new `moov`.
Uint8List? _lighten(Mp4Box moov, RandomAccessFile file) {
  final films = [
    ...moov
        .all('trak')
        .where(
          (track) =>
              String.fromCharCodes(track.one('mdia/hdlr')!.bytes, 8, 12) ==
              'vide',
        ),
  ];
  // Films in fragments list their pictures elsewhere.
  if (films.length != 1 || moov.one('mvex') != null) return null;
  final list = films.single.one('mdia/minf/stbl')!;
  final pictures = _picturesIn(list);
  final timescale = _timescale(films.single.one('mdia/mdhd')!);
  final length = pictures.last.time + pictures.last.length;
  if (pictures.length * timescale / length < 45) return null;

  if (!_markSpare(pictures, list, file)) return null;
  final left = _leaveOut(pictures);
  if (left.length > pictures.length * 0.7) return null;
  return _rebuilt(moov, list, _listOf(left, list, length));
}

int _timescale(Mp4Box head) => head.data.getUint32(head.version == 0 ? 12 : 20);

class _Picture {
  _Picture({
    required this.at,
    required this.size,
    required this.time,
    required this.length,
    required this.delay,
    required this.isKey,
  });

  /// Where it is in the file.
  final int at;
  final int size;

  /// When it is decoded; it is shown [delay] later.
  final int time;
  final int length;
  final int delay;
  final bool isKey;

  /// No other picture is built on it.
  bool isSpare = false;
}

List<_Picture> _picturesIn(Mp4Box list) {
  final sizes = list.one('stsz')!.data;
  final count = sizes.getUint32(8);
  final places = _places(list, count, (i) => _size(sizes, i));
  final lengths = _runs(list.one('stts')!, count);
  final delays = switch (list.one('ctts')) {
    null => List.filled(count, 0),
    final box => _runs(box, count),
  };
  final keys = switch (list.one('stss')?.data) {
    null => null,
    final data => {
      for (var i = 0; i < data.getUint32(4); i++) data.getUint32(8 + i * 4) - 1,
    },
  };
  var time = 0;
  return [
    for (var i = 0; i < count; i++)
      _Picture(
        at: places[i],
        size: _size(sizes, i),
        time: (time += lengths[i]) - lengths[i],
        length: lengths[i],
        delay: delays[i],
        isKey: keys?.contains(i) ?? true,
      ),
  ];
}

int _size(ByteData sizes, int i) => switch (sizes.getUint32(4)) {
  0 => sizes.getUint32(12 + i * 4),
  final same => same,
};

/// One value for each picture, from a list of how many have the same.
List<int> _runs(Mp4Box box, int count) {
  final data = box.data;
  final values = [
    for (var i = 0; i < data.getUint32(4); i++)
      ...List.filled(
        data.getUint32(8 + i * 8),
        // Some write negative delays in version 0 too.
        box.type == 'ctts'
            ? data.getInt32(12 + i * 8)
            : data.getUint32(12 + i * 8),
      ),
  ];
  if (values.length < count) throw const FormatException('Too few times');
  return values;
}

List<int> _places(Mp4Box list, int count, int Function(int) size) {
  final short = list.one('stco')?.data;
  final long = list.one('co64')?.data;
  final chunks = (short ?? long)!.getUint32(4);
  int chunkAt(int i) =>
      short?.getUint32(8 + i * 4) ?? long!.getUint64(8 + i * 8);

  final groups = list.one('stsc')!.data;
  final places = <int>[];
  for (var i = 0; i < groups.getUint32(4); i++) {
    final from = groups.getUint32(8 + i * 12) - 1;
    final inEach = groups.getUint32(12 + i * 12);
    final isLast = i + 1 == groups.getUint32(4);
    final to = isLast ? chunks : groups.getUint32(20 + i * 12) - 1;
    for (var chunk = from; chunk < to; chunk++) {
      var at = chunkAt(chunk);
      for (var k = 0; k < inEach && places.length < count; k++) {
        places.add(at);
        at += size(places.length - 1);
      }
    }
  }
  if (places.length < count) throw const FormatException('Too few places');
  return places;
}

/// Finds the pictures that no other needs; false for a kind it does not know.
bool _markSpare(List<_Picture> pictures, Mp4Box list, RandomAccessFile file) {
  final kinds = [...list.one('stsd')!.inside(from: 8)];
  if (kinds.length != 1) return false;
  final hevc = kinds.single.one('hvcC', from: 78);
  final avc = kinds.single.one('avcC', from: 78);
  if (hevc == null && avc == null) return false;
  final sizeLength = ((hevc?.bytes[21] ?? avc!.bytes[4]) & 3) + 1;

  final layers = <int>[];
  for (final picture in pictures) {
    final head = _headOf(picture, file, sizeLength, isHevc: hevc != null);
    if (hevc == null) {
      picture.isSpare = head[0] >> 5 & 3 == 0;
      layers.add(0);
    } else {
      final type = head[0] >> 1 & 0x3F;
      picture.isSpare = type < 16 && type.isEven;
      layers.add(head[1] & 7);
    }
  }
  // Those of a lower layer may still be needed by a higher one.
  final top = layers.reduce((a, b) => a > b ? a : b);
  for (final (i, picture) in pictures.indexed) {
    if (layers[i] != top || picture.isKey) picture.isSpare = false;
  }
  return true;
}

/// The first two bytes of the picture itself, after what is said about it.
Uint8List _headOf(
  _Picture picture,
  RandomAccessFile file,
  int sizeLength, {
  required bool isHevc,
}) {
  final end = picture.at + picture.size;
  for (var at = picture.at; at + sizeLength + 2 <= end;) {
    file.setPositionSync(at);
    final bytes = file.readSync(sizeLength + 2);
    final head = Uint8List.sublistView(bytes, sizeLength);
    final isPicture = isHevc
        ? head[0] >> 1 & 0x3F < 32
        : head[0] & 0x1F >= 1 && head[0] & 0x1F <= 5;
    if (isPicture) return head;
    at += sizeLength;
    for (var i = 0; i < sizeLength; i++) {
      at += bytes[i] << 8 * (sizeLength - 1 - i);
    }
  }
  throw const FormatException('No picture');
}

/// Never two that are shown one after the other, so the film stays smooth.
List<_Picture> _leaveOut(List<_Picture> pictures) {
  final shown = [...pictures]
    ..sort((a, b) => (a.time + a.delay).compareTo(b.time + b.delay));
  final out = <_Picture>{};
  _Picture? before;
  for (final picture in shown) {
    if (picture.isSpare && before != null && !out.contains(before)) {
      out.add(picture);
    }
    before = picture;
  }
  return [...pictures.where((picture) => !out.contains(picture))];
}

/// The new list of the pictures, each with a place of its own.
Uint8List _listOf(List<_Picture> pictures, Mp4Box old, int end) {
  final count = pictures.length;
  int lengthOf(int i) =>
      (i + 1 < count ? pictures[i + 1].time : end) - pictures[i].time;
  final delays = old.one('ctts');
  return _box('stbl', [
    _box('stsd', [old.one('stsd')!.bytes]),
    _box('stts', [
      _numbers([0, count]),
      for (var i = 0; i < count; i++) _numbers([1, lengthOf(i)]),
    ]),
    if (delays != null)
      _box('ctts', [
        _numbers([delays.data.getUint32(0), count]),
        for (final picture in pictures) _numbers([1, picture.delay]),
      ]),
    _box('stss', [
      _numbers([0, pictures.where((picture) => picture.isKey).length]),
      _numbers([
        for (final (i, picture) in pictures.indexed)
          if (picture.isKey) i + 1,
      ]),
    ]),
    _box('stsz', [
      _numbers([0, 0, count]),
      _numbers([for (final picture in pictures) picture.size]),
    ]),
    _box('stsc', [
      _numbers([0, 1, 1, 1, 1]),
    ]),
    _box('co64', [
      _numbers([0, count]),
      _numbers([
        for (final picture in pictures) ...[
          picture.at >> 32,
          picture.at & 0xFFFFFFFF,
        ],
      ]),
    ]),
  ]);
}

/// [box] with [list] in place of [old], which is somewhere inside.
Uint8List _rebuilt(Mp4Box box, Mp4Box old, Uint8List list) {
  final at = old.bytes.offsetInBytes;
  return _box(box.type, [
    for (final part in box.inside())
      if (part.bytes.offsetInBytes == at)
        list
      else if (part.bytes.offsetInBytes < at &&
          part.bytes.offsetInBytes + part.bytes.length > at)
        _rebuilt(part, old, list)
      else
        _box(part.type, [part.bytes]),
  ]);
}

Uint8List _box(String type, List<Uint8List> parts) {
  final size = parts.fold(8, (sum, part) => sum + part.length);
  final builder = BytesBuilder(copy: false)
    ..add(_numbers([size]))
    ..add(type.codeUnits);
  parts.forEach(builder.add);
  return builder.toBytes();
}

Uint8List _numbers(List<int> values) {
  final data = ByteData(values.length * 4);
  for (final (i, value) in values.indexed) {
    data.setUint32(i * 4, value);
  }
  return data.buffer.asUint8List();
}
