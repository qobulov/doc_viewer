import 'dart:convert';
import 'dart:typed_data';

/// One value of ASN.1, the format of certificates. Also reads the form without
/// lengths (BER), which Java programs write.
class Der {
  Der._(this.tag, this.content, this._endsAt);

  factory Der.parse(Uint8List bytes) => _read(bytes, 0, 0);

  static const integer = 0x02;
  static const octets = 0x04;
  static const objectId = 0x06;
  static const sequence = 0x30;

  final int tag;
  final Uint8List content;
  final int _endsAt;

  bool get isConstructed => tag & 0x20 != 0;

  static Der _read(Uint8List bytes, int start, int depth) {
    // Deeper than any certificate: a damaged or hostile file.
    if (depth > 60) throw const FormatException('Too deep');
    if (start + 2 > bytes.length) throw const FormatException('Cut');
    final tag = bytes[start];
    var at = start + 2;
    var length = bytes[start + 1];
    if (length == 0x80) {
      final first = at;
      while (at + 2 > bytes.length || bytes[at] != 0 || bytes[at + 1] != 0) {
        at = _read(bytes, at, depth + 1)._endsAt;
      }
      return Der._(tag, Uint8List.sublistView(bytes, first, at), at + 2);
    }
    if (length > 0x80) {
      final count = length & 0x7F;
      if (count > 4 || at + count > bytes.length) {
        throw const FormatException('Wrong length');
      }
      length = 0;
      for (var i = 0; i < count; i++) {
        length = length << 8 | bytes[at++];
      }
    }
    if (at + length > bytes.length) throw const FormatException('Cut');
    return Der._(
      tag,
      Uint8List.sublistView(bytes, at, at + length),
      at + length,
    );
  }

  late final List<Der> children = () {
    final result = <Der>[];
    for (var at = 0; at < content.length;) {
      final child = _read(content, at, 0);
      result.add(child);
      at = child._endsAt;
    }
    return result;
  }();

  Der operator [](int index) =>
      children.elementAtOrNull(index) ??
      (throw const FormatException('A part is missing'));

  /// The bytes of a text or of [octets], which may come in pieces.
  Uint8List get bytes => isConstructed
      ? Uint8List.fromList([for (final part in children) ...part.bytes])
      : content;

  int get number =>
      content.fold(0, (number, byte) => (number << 8 | byte) & 0xFFFFFFFF);

  String get hex =>
      [for (final byte in content) byte.toRadixString(16).padLeft(2, '0')]
          .join(' ')
          .toUpperCase();

  /// Like "1.2.840.113549".
  String get id {
    final parts = <int>[];
    var number = 0;
    for (final byte in content) {
      number = number << 7 | byte & 0x7F;
      if (byte & 0x80 != 0) continue;
      if (parts.isEmpty) {
        final first = number < 80 ? number ~/ 40 : 2;
        parts.addAll([first, number - 40 * first]);
      } else {
        parts.add(number);
      }
      number = 0;
    }
    return parts.join('.');
  }

  String get text {
    final data = bytes;
    return switch (tag & 0x1F) {
      0x1E => String.fromCharCodes([
        for (var i = 0; i + 1 < data.length; i += 2) data[i] << 8 | data[i + 1],
      ]),
      0x0C => utf8.decode(data, allowMalformed: true),
      _ => latin1.decode(data),
    };
  }

  /// UTCTime or GeneralizedTime.
  DateTime? get time {
    final digits = text;
    final full = tag == 0x17
        ? '${(int.tryParse(digits.substring(0, 2)) ?? 0) < 50 ? 20 : 19}$digits'
        : digits;
    if (full.length < 14) return null;
    return DateTime.tryParse(
      '${full.substring(0, 8)}T${full.substring(8, 14)}Z',
    );
  }
}
