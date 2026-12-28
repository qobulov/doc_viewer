import 'dart:convert';
import 'dart:typed_data';

/// Android packs the XML files of an APK into a binary form. This turns it back
/// into text; names of resources are only known as numbers.
bool isCompiledXml(Uint8List bytes) =>
    bytes.length > 16 &&
    bytes[0] == 3 &&
    bytes[1] == 0 &&
    bytes[2] == 8 &&
    bytes[3] == 0;

String readCompiledXml(Uint8List bytes) => _CompiledXml(bytes).read();

class _CompiledXml {
  _CompiledXml(Uint8List bytes)
    : _bytes = bytes,
      _data = ByteData.sublistView(bytes);

  final Uint8List _bytes;
  final ByteData _data;
  var _texts = const <String>[];

  /// The numbers that Android gives to attributes, in the order of the texts.
  var _ids = const <int>[];
  final _prefixes = <String, String>{};
  final _undeclared = <String>{};
  final _out = StringBuffer('<?xml version="1.0" encoding="utf-8"?>\n');
  int _depth = 0;

  /// The last start tag is still open, without its ">".
  bool _isTagOpen = false;

  int _u16(int at) => _data.getUint16(at, Endian.little);
  int _u32(int at) => _data.getUint32(at, Endian.little);

  String read() {
    var at = _u16(2);
    while (at + 8 <= _bytes.length) {
      final size = _u32(at + 4);
      if (size < 8 || at + size > _bytes.length) break;
      final body = at + _u16(at + 2);
      switch (_u16(at)) {
        case 0x0001:
          _texts = _readTexts(at);
        case 0x0180:
          _ids = [for (var i = body; i < at + size; i += 4) _u32(i)];
        case 0x0100:
          _prefixes[_text(_u32(body + 4))] = _text(_u32(body));
          _undeclared.add(_text(_u32(body + 4)));
        case 0x0102:
          _start(body);
        case 0x0103:
          _end(body);
        case 0x0104:
          _closeTag();
          _out.writeln('${'    ' * _depth}${_escape(_text(_u32(body)))}');
      }
      at += size;
    }
    return _out.toString();
  }

  List<String> _readTexts(int chunk) {
    final count = _u32(chunk + 8);
    final isUtf8 = _u32(chunk + 16) & 0x100 != 0;
    final start = chunk + _u32(chunk + 20);
    final offsets = chunk + _u16(chunk + 2);
    return [
      for (var i = 0; i < count; i++)
        isUtf8
            ? _utf8Text(start + _u32(offsets + 4 * i))
            : _utf16Text(start + _u32(offsets + 4 * i)),
    ];
  }

  String _utf8Text(int start) {
    // The length in letters, then in bytes; each takes one or two bytes.
    var at = start + (_bytes[start] & 0x80 != 0 ? 2 : 1);
    var length = _bytes[at++];
    if (length & 0x80 != 0) length = (length & 0x7F) << 8 | _bytes[at++];
    return utf8.decode(
      Uint8List.sublistView(_bytes, at, at + length),
      allowMalformed: true,
    );
  }

  String _utf16Text(int start) {
    var at = start + 2;
    var length = _u16(start);
    if (length & 0x8000 != 0) {
      length = (length & 0x7FFF) << 16 | _u16(at);
      at += 2;
    }
    return String.fromCharCodes([
      for (var i = 0; i < length; i++) _u16(at + 2 * i),
    ]);
  }

  String _text(int index) => _texts.elementAtOrNull(index) ?? '';

  void _closeTag() {
    if (_isTagOpen) _out.writeln('>');
    _isTagOpen = false;
  }

  void _start(int body) {
    _closeTag();
    final indent = '    ' * _depth;
    _out.write('$indent<${_name(_u32(body), _u32(body + 4))}');
    final attributes = [
      for (final link in _undeclared)
        'xmlns:${_prefixes[link]}="${_escape(link)}"',
      for (var i = 0; i < _u16(body + 12); i++)
        _attribute(body + _u16(body + 8) + i * _u16(body + 10)),
    ];
    _undeclared.clear();
    for (final attribute in attributes) {
      _out.write(
        attributes.length == 1 ? ' $attribute' : '\n$indent    $attribute',
      );
    }
    _isTagOpen = true;
    _depth++;
  }

  void _end(int body) {
    _depth--;
    if (_isTagOpen) {
      _out.writeln(' />');
    } else {
      _out.writeln('${'    ' * _depth}</${_name(_u32(body), _u32(body + 4))}>');
    }
    _isTagOpen = false;
  }

  String _name(int space, int name) {
    var text = _text(name);
    if (text.isEmpty) text = 'id_${_hex(_ids.elementAtOrNull(name) ?? 0)}';
    final prefix = _prefixes[_text(space)] ?? '';
    return prefix.isEmpty || space == 0xFFFFFFFF ? text : '$prefix:$text';
  }

  String _attribute(int at) =>
      '${_name(_u32(at), _u32(at + 4))}='
      '"${_escape(_value(_bytes[at + 15], _u32(at + 16)))}"';

  String _value(int type, int data) => switch (type) {
    0x00 => '',
    0x01 || 0x07 => '@0x${_hex(data)}',
    0x02 || 0x08 => '?0x${_hex(data)}',
    0x03 => _text(data),
    0x04 => '${(ByteData(4)..setUint32(0, data)).getFloat32(0)}',
    0x05 => '${_scaled(data)}${_sizes.elementAtOrNull(data & 0xF) ?? ''}',
    0x06 => '${_scaled(data) * 100}%${data & 0xF == 1 ? 'p' : ''}',
    0x11 => '0x${data.toRadixString(16)}',
    0x12 => '${data != 0}',
    >= 0x1C && <= 0x1F => '#${_hex(data)}',
    _ => '${data.toSigned(32)}',
  };

  static const _sizes = ['px', 'dp', 'sp', 'pt', 'in', 'mm'];

  /// 24 bits with the point at one of four places.
  static double _scaled(int data) =>
      (data & 0xFFFFFF00).toSigned(32) /
      const [256, 32768, 8388608, 2147483648][data >> 4 & 3];

  static String _hex(int number) => number.toRadixString(16).padLeft(8, '0');

  static String _escape(String text) =>
      const HtmlEscape(HtmlEscapeMode(escapeLtGt: true, escapeQuot: true))
          .convert(text);
}
