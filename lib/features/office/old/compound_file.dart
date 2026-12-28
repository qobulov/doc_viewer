import 'dart:typed_data';

import '../office_package.dart';

/// Words of a little-endian file; reading behind the end throws a [RangeError].
extension LittleEndian on Uint8List {
  ByteData get _data => ByteData.sublistView(this);

  int u16(int at) => _data.getUint16(at, Endian.little);
  int i16(int at) => _data.getInt16(at, Endian.little);
  int u32(int at) => _data.getUint32(at, Endian.little);
  int i32(int at) => _data.getInt32(at, Endian.little);
  double f64(int at) => _data.getFloat64(at, Endian.little);

  /// A part that shares the memory.
  Uint8List part(int start, int length) =>
      Uint8List.sublistView(this, start, start + length);

  String utf16(int start, int length) => String.fromCharCodes([
    for (var i = 0; i < length; i++) u16(start + 2 * i),
  ]);
}

/// The container of DOC, XLS and PPT files: a small file system in a file.
class CompoundFile {
  CompoundFile(this._bytes) {
    if (!isCompoundFile(_bytes)) {
      throw const DamagedOfficeFileException('This is no old Office document');
    }
    _sectorSize = 1 << _bytes.u16(30);
    _smallSize = 1 << _bytes.u16(32);
    if (_sectorSize < 512 || _sectorSize > 4096 || _smallSize > _sectorSize) {
      throw const DamagedOfficeFileException('Wrong sector size');
    }
    _table = _readTable();
    _readDirectory();
  }

  static bool isCompoundFile(Uint8List bytes) =>
      bytes.length > 512 &&
      bytes.u32(0) == 0xE011CFD0 &&
      bytes.u32(4) == 0xE11AB1A1;

  static const _lastSector = 0xFFFFFFFA;

  final Uint8List _bytes;
  late final int _sectorSize;
  late final int _smallSize;

  /// For each sector the next one of the same stream.
  late final List<int> _table;
  late final List<int> _smallTable;
  late final Uint8List _smallSectors;
  final _streams = <String, ({int start, int size})>{};

  Uint8List _sector(int number) {
    final start = (number + 1) * _sectorSize;
    // The last sector of a file may be cut.
    if (start >= _bytes.length) throw RangeError.index(number, _bytes);
    if (start + _sectorSize <= _bytes.length) {
      return _bytes.part(start, _sectorSize);
    }
    return Uint8List(_sectorSize)
      ..setAll(0, Uint8List.sublistView(_bytes, start));
  }

  static List<int> _numbers(Uint8List bytes) => [
    for (var at = 0; at + 4 <= bytes.length; at += 4) bytes.u32(at),
  ];

  List<int> _readTable() {
    final parts = _numbers(_bytes.part(76, 109 * 4));
    var next = _bytes.u32(68);
    // A damaged file could have a circle here.
    final maxSectors = _bytes.length ~/ _sectorSize;
    for (var i = 0; next < _lastSector && i < maxSectors; i++) {
      final more = _numbers(_sector(next));
      next = more.removeLast();
      parts.addAll(more);
    }
    return [
      for (final part in parts)
        if (part < _lastSector) ..._numbers(_sector(part)),
    ];
  }

  Uint8List _chain(int start) {
    final result = BytesBuilder(copy: false);
    var next = start;
    for (var i = 0; next < _lastSector; i++) {
      if (i > _table.length) {
        throw const DamagedOfficeFileException('A stream has no end');
      }
      result.add(_sector(next));
      next = _table[next];
    }
    return result.takeBytes();
  }

  void _readDirectory() {
    final directory = _chain(_bytes.u32(48));
    var small = (start: _lastSector, size: 0);
    for (var at = 0; at + 128 <= directory.length; at += 128) {
      final nameLength = directory.u16(at + 64) ~/ 2 - 1;
      final place = (
        start: directory.u32(at + 116),
        size: directory.u32(at + 120),
      );
      switch (directory[at + 66]) {
        case 5:
          small = place;
        case 2 when nameLength > 0 && nameLength < 32:
          // The first one is the document; others may be embedded in it.
          _streams.putIfAbsent(
            directory.utf16(at, nameLength).toLowerCase(),
            () => place,
          );
      }
    }
    _smallSectors = _chain(small.start);
    _smallTable = _numbers(_chain(_bytes.u32(60)));
  }

  /// Null when there is no stream with this name.
  Uint8List? stream(String name) {
    final place = _streams[name.toLowerCase()];
    if (place == null) return null;
    final bytes = place.size < _bytes.u32(56)
        ? _smallChain(place.start)
        : _chain(place.start);
    return place.size < bytes.length ? bytes.part(0, place.size) : bytes;
  }

  Uint8List _smallChain(int start) {
    final result = BytesBuilder(copy: false);
    var next = start;
    for (var i = 0; next < _lastSector; i++) {
      if (i > _smallTable.length) {
        throw const DamagedOfficeFileException('A stream has no end');
      }
      result.add(_smallSectors.part(next * _smallSize, _smallSize));
      next = _smallTable[next];
    }
    return result.takeBytes();
  }
}
