import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

/// Some sites take only 30 pictures a second, so films of 60 are sent there with
/// all their times doubled. The picture then runs at half its speed, while the
/// sound, which has no pictures to stretch, does not. How long the sound really
/// is tells how many times too slow the film is.
///
/// Gives a copy with the right times, or null for a film that is as it should be.
/// The caller deletes the copy.
Future<File?> correctedFilm(String path) async {
  try {
    final folder = await _folder;
    // iOS wants to see the ending.
    final copy = '${folder.path}/${_next++}.mp4';
    return await Isolate.run(() => correctFilm(path, copy)) ? File(copy) : null;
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

/// Writes the corrected film to [copy]; false when there is nothing to correct.
bool correctFilm(String path, String copy) {
  final file = File(path).openSync();
  final int start;
  final Uint8List moov;
  try {
    final found = _findMoov(file);
    if (found == null) return false;
    start = found.start;
    file.setPositionSync(start);
    moov = file.readSync(found.length);
  } finally {
    file.closeSync();
  }
  if (!_correct(_Box('moov', moov, 0, moov.length))) return false;
  final target = File(path).copySync(copy).openSync(mode: FileMode.append);
  try {
    // The same length, so the pictures and the sound stay where they are.
    target
      ..setPositionSync(start)
      ..writeFromSync(moov);
  } finally {
    target.closeSync();
  }
  return true;
}

const _maxMoov = 64 << 20;

/// The part with the times, at the start or at the end of the file.
({int start, int length})? _findMoov(RandomAccessFile file) {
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
      return size > _maxMoov || at + size > end
          ? null
          : (start: at + headSize, length: size - headSize);
    }
    at += size;
  }
  return null;
}

/// Changes the times in [moov] when they are wrong.
bool _correct(_Box moov) {
  final tracks = [...moov.all('trak').map(_Track.new)];
  final sounds = [...tracks.where((track) => track.kind == 'soun')];
  final films = [...tracks.where((track) => track.kind == 'vide')];
  if (sounds.length != 1 || films.length != 1) return false;
  final sound = _Sound.of(sounds.single);
  if (sound == null) return false;
  final times = _timesTooSlow(sound, films.single);
  if (times == null) return false;

  _shorten(moov.one('mvhd')!, times);
  for (final track in tracks) {
    track.shorten(times);
    if (track.kind != 'soun') track.timescale *= times;
  }
  sound.runOn();
  return true;
}

/// Null unless it is a whole number: a film with pauses in its sound is right.
int? _timesTooSlow(_Sound sound, _Track film) {
  final stretch = sound.stretch;
  final times = stretch.round();
  if (times < 2 || times > 4 || (stretch - times).abs() > 0.03) return null;
  // The sound may end a little before the film.
  if ((film.seconds / sound.track.seconds - 1).abs() > 0.2) return null;
  return film.count * times / film.seconds <= 125 && sound.isEven
      ? times
      : null;
}

/// The length in a head of the film or of a track.
void _shorten(_Box head, int times) {
  final isTrack = head.type == 'tkhd';
  if (head.version == 0) {
    final at = isTrack ? 20 : 16;
    head.data.setUint32(at, head.data.getUint32(at) ~/ times);
  } else {
    final at = isTrack ? 28 : 24;
    head.data.setUint64(at, head.data.getUint64(at) ~/ times);
  }
}

class _Box {
  _Box(this.type, Uint8List bytes, int start, int end)
    : bytes = Uint8List.sublistView(bytes, start, end);

  final String type;

  /// Without the size and the type.
  final Uint8List bytes;
  late final data = ByteData.sublistView(bytes);

  int get version => bytes[0];

  Iterable<_Box> all(String type, {int from = 0}) sync* {
    for (var at = from; at + 8 <= bytes.length;) {
      final size = data.getUint32(at);
      if (size < 8 || at + size > bytes.length) return;
      final found = String.fromCharCodes(bytes, at + 4, at + 8);
      if (found == type) yield _Box(found, bytes, at + 8, at + size);
      at += size;
    }
  }

  _Box? one(String path, {int from = 0}) {
    _Box? box = this;
    for (final type in path.split('/')) {
      box = box!.all(type, from: from).firstOrNull;
      if (box == null) return null;
    }
    return box;
  }
}

class _Track {
  _Track(this.box);

  final _Box box;
  late final _head = box.one('mdia/mdhd')!;

  /// How many of each length follow each other.
  late final times = box.one('mdia/minf/stbl/stts')!;

  late final kind = String.fromCharCodes(box.one('mdia/hdlr')!.bytes, 8, 12);

  int get _scaleAt => _head.version == 0 ? 12 : 20;
  int get timescale => _head.data.getUint32(_scaleAt);
  set timescale(int value) => _head.data.setUint32(_scaleAt, value);

  set length(int value) => _head.version == 0
      ? _head.data.setUint32(16, value)
      : _head.data.setUint64(24, value);

  late final List<({int count, int each})> runs = [
    for (var i = 0; i < times.data.getUint32(4); i++)
      (
        count: times.data.getUint32(8 + i * 8),
        each: times.data.getUint32(12 + i * 8),
      ),
  ];
  late final count = runs.fold(0, (sum, run) => sum + run.count);
  late final double seconds =
      runs.fold(0, (sum, run) => sum + run.count * run.each) / timescale;

  void shorten(int times) {
    _shorten(box.one('tkhd')!, times);
    final edits = box.one('edts/elst');
    if (edits == null) return;
    final data = edits.data;
    for (var i = 0; i < data.getUint32(4); i++) {
      if (edits.version == 0) {
        final at = 8 + i * 12;
        data.setUint32(at, data.getUint32(at) ~/ times);
      } else {
        final at = 8 + i * 20;
        data.setUint64(at, data.getUint64(at) ~/ times);
      }
    }
  }
}

/// AAC, where each part has 1024 samples.
class _Sound {
  _Sound._(this.track, this.rate);

  static _Sound? of(_Track track) {
    final kinds = track.box.one('mdia/minf/stbl/stsd');
    final description = kinds?.one('mp4a', from: 8)?.one('esds', from: 28);
    final rate = description == null ? null : _rateIn(description.bytes);
    if (rate == null || track.count < 40) return null;
    // Only then is the length of a part a whole number.
    return 1024 * track.timescale % rate == 0 ? _Sound._(track, rate) : null;
  }

  final _Track track;

  /// Samples a second.
  final int rate;

  int get _each => 1024 * track.timescale ~/ rate;

  /// How many times longer the parts last than they sound. The first ones and
  /// the last are left out: they often keep their own length.
  double get stretch {
    const edge = 8;
    var (at, count, time) = (0, 0, 0);
    for (final run in track.runs) {
      final from = max(at, edge);
      final to = min(at + run.count, track.count - edge);
      if (to > from) {
        count += to - from;
        time += (to - from) * run.each;
      }
      at += run.count;
    }
    return time / count / _each;
  }

  /// True when it is stretched everywhere, not silent for a while.
  bool get isEven {
    final whole = track.seconds * track.timescale / track.count;
    var (count, time) = (0, 0);
    for (final run in track.runs) {
      count += run.count;
      time += run.count * run.each;
      final expected = count * whole;
      if ((time - expected).abs() > track.timescale * 0.5) return false;
    }
    return true;
  }

  /// Each part begins where the one before it ends.
  void runOn() {
    final (:data, :bytes) = (data: track.times.data, bytes: track.times.bytes);
    data
      ..setUint32(4, 1)
      ..setUint32(8, track.count)
      ..setUint32(12, _each);
    final rest = bytes.length - 16;
    if (rest > 0) {
      // What is left of the list becomes a box without a meaning.
      ByteData.sublistView(bytes.buffer.asUint8List(bytes.offsetInBytes - 8, 4))
          .setUint32(0, 8 + 16);
      data.setUint32(16, rest);
      bytes
        ..setAll(20, 'free'.codeUnits)
        ..fillRange(24, bytes.length, 0);
    }
    track.length = track.count * _each;
  }
}

const _rates = [
  96000,
  88200,
  64000,
  48000,
  44100,
  32000,
  24000,
  22050,
  16000,
  12000,
  11025, //
  8000, 7350,
];

/// The rate in the description of AAC sound.
int? _rateIn(Uint8List bytes) {
  var at = 4;

  /// The type of the part at [at], which then is where its content begins.
  int next() {
    final type = bytes[at++];
    while (bytes[at++] & 0x80 != 0) {}
    return type;
  }

  if (next() != 3) return null;
  final flags = bytes[at + 2];
  // Other flags are for streams, not for files.
  if (flags & 0xE0 != 0) return null;
  at += 3;
  if (next() != 4 || bytes[at] != 0x40) return null;
  at += 13;
  if (next() != 5) return null;
  final config = bytes[at] << 8 | bytes[at + 1];
  final rate = config >> 7 & 0xF;
  // Type 31 and rate 15 are written in another way, and rare.
  return config >> 11 == 31 || rate >= _rates.length ? null : _rates[rate];
}
