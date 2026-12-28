import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/painting.dart';

import '../../viewer/text_lines.dart' show decodeWindows1251;
import '../docx_reader.dart';
import '../office_package.dart';
import '../styled_text.dart';

Future<List<DocBlock>> readRtf(String path) =>
    Isolate.run(() async => RtfReader(await File(path).readAsBytes()).read());

/// The settings that a "{" saves and a "}" brings back.
class _State {
  bool isSkipped = false;
  bool isMarker = false;
  bool isPicture = false;
  bool isColorTable = false;
  bool isFontTable = false;
  RunLook look = const RunLook(size: 12);
  int font = 0;

  /// How many signs stand for a "\u" in old programs.
  int fallbackLength = 1;

  _State copy() => _State()
    ..isSkipped = isSkipped
    ..isMarker = isMarker
    ..isPicture = isPicture
    ..isColorTable = isColorTable
    ..isFontTable = isFontTable
    ..look = look
    ..font = font
    ..fallbackLength = fallbackLength;
}

class RtfReader {
  RtfReader(this._bytes) {
    if (!String.fromCharCodes(_bytes.take(5)).startsWith(r'{\rtf')) {
      throw const DamagedOfficeFileException('This is no RTF document');
    }
  }

  /// Parts without text of the page.
  static const _skipped = {
    'stylesheet', 'info', 'header', 'headerl', 'headerr', 'headerf', //
    'footer', 'footerl', 'footerr', 'footerf', 'footnote', 'fldinst',
    'nonshppict', 'object', 'datafield', 'themedata', 'xmlnstbl',
    'listtable', 'listoverridetable', 'generator', 'annotation',
  };
  static const _signs = {
    'tab': '\t', 'line': '\n', 'emdash': '—', 'endash': '–', //
    'lquote': '‘', 'rquote': '’', 'ldblquote': '“', 'rdblquote': '”',
    'bullet': '•', 'emspace': ' ', 'enspace': ' ',
  };

  final Uint8List _bytes;
  int _at = 0;
  var _state = _State();
  final _saved = <_State>[];
  final _colors = <Color?>[];
  final _color = [0, 0, 0];

  /// The fonts with Cyrillic letters.
  final _cyrillic = <int>{};
  bool _isCyrillic = false;
  int _toSkip = 0;

  final _blocks = <DocBlock>[];
  var _cell = <DocBlock>[];
  final _cells = <List<DocBlock>>[];
  final _edges = <double>[];
  int _count = 0;

  final _pieces = <String>[];
  final _looks = <RunLook>[];
  final _text = StringBuffer();
  final _marker = StringBuffer();
  final _images = <DocImage>[];
  TextAlign _align = TextAlign.start;
  double _indent = 0;
  double _spaceAfter = 0;
  bool _isInTable = false;

  var _picture = BytesBuilder();
  int? _halfByte;
  bool _isKnownPicture = false;
  double _width = 0, _height = 0;

  List<DocBlock> read() {
    while (_at < _bytes.length) {
      final byte = _bytes[_at++];
      switch (byte) {
        case 0x7B: // {
          _endRun();
          _saved.add(_state.copy());
        case 0x7D: // }
          _endRun();
          if (_state.isPicture && !_saved.last.isPicture) _endPicture();
          if (_saved.isEmpty) return _finish();
          _state = _saved.removeLast();
        case 0x5C: // \
          _command();
        case 0x0A || 0x0D:
          break;
        default:
          _plainByte(byte);
      }
    }
    return _finish();
  }

  List<DocBlock> _finish() {
    _endRun();
    if (_pieces.isNotEmpty || _images.isNotEmpty) _endParagraph();
    _endTable();
    return _blocks;
  }

  // --- Letters ---

  void _plainByte(int byte) {
    if (_toSkip > 0) {
      _toSkip--;
    } else if (_state.isPicture) {
      final digit = int.tryParse(String.fromCharCode(byte), radix: 16);
      if (digit == null || !_isKnownPicture) return;
      if (_halfByte case final high?) {
        _picture.addByte(high * 16 + digit);
        _halfByte = null;
      } else {
        _halfByte = digit;
      }
    } else if (_state.isColorTable) {
      if (byte != 0x3B) return;
      // The first color is empty: "as usual".
      _colors.add(
        _colors.isEmpty
            ? null
            : Color.fromARGB(255, _color[0], _color[1], _color[2]),
      );
      _color.fillRange(0, 3, 0);
    } else {
      _write(_decode(byte));
    }
  }

  String _decode(int byte) {
    if (byte < 0x80) return String.fromCharCode(byte);
    if (_isCyrillic || _cyrillic.contains(_state.font)) {
      return decodeWindows1251(Uint8List.fromList([byte]));
    }
    // The signs between 0x80 and 0x9F are not where Unicode has them.
    const signs = '€\u0081‚ƒ„…†‡ˆ‰Š‹Œ\u008DŽ\u008F\u0090‘’“”•–—˜™š›œ\u009DžŸ';
    return byte < 0xA0 ? signs[byte - 0x80] : String.fromCharCode(byte);
  }

  void _write(String text) {
    if (_state.isSkipped || _state.isFontTable || _state.isColorTable) return;
    (_state.isMarker ? _marker : _text).write(text);
  }

  // --- Commands ---

  void _command() {
    if (_at >= _bytes.length) return;
    final first = _bytes[_at];
    if (!_isLetter(first)) {
      _at++;
      return _sign(first);
    }
    final start = _at;
    while (_at < _bytes.length && _isLetter(_bytes[_at])) {
      _at++;
    }
    final name = String.fromCharCodes(_bytes, start, _at);
    final numberStart = _at;
    if (_at < _bytes.length && _bytes[_at] == 0x2D) _at++;
    while (_at < _bytes.length && _bytes[_at] ^ 0x30 <= 9) {
      _at++;
    }
    final number = int.tryParse(String.fromCharCodes(_bytes, numberStart, _at));
    if (_at < _bytes.length && _bytes[_at] == 0x20) _at++;
    _word(name, number);
  }

  static bool _isLetter(int byte) =>
      (byte | 0x20) >= 0x61 && (byte | 0x20) <= 0x7A;

  void _sign(int sign) {
    switch (sign) {
      case 0x27: // \'e0
        if (_at + 2 > _bytes.length) return;
        final code = String.fromCharCodes(_bytes, _at, _at + 2);
        _at += 2;
        if (_toSkip > 0) {
          _toSkip--;
        } else if (int.tryParse(code, radix: 16) case final byte?) {
          _write(_decode(byte));
        }
      case 0x2A: // \* begins a part that a reader may not know.
        final isPicture = String.fromCharCodes(_bytes.skip(_at).take(9))
            .startsWith(r'\shppict');
        if (!isPicture) _state.isSkipped = true;
      case 0x7E:
        _write('\u00A0');
      case 0x5F:
        _write('\u2011');
      case 0x5C || 0x7B || 0x7D:
        _write(String.fromCharCode(sign));
    }
  }

  void _word(String name, int? number) {
    if (_skipped.contains(name)) {
      _state.isSkipped = true;
      return;
    }
    final isOn = number != 0;
    switch (name) {
      case 'fonttbl':
        _state.isFontTable = true;
      case 'colortbl':
        _state.isColorTable = true;
      case 'listtext' || 'pntext':
        _endRun();
        _state
          ..isMarker = true
          ..isSkipped = false;
      case 'ansicpg':
        _isCyrillic = number == 1251;
      case 'f':
        _state.font = number ?? 0;
      case 'fcharset':
        if (number == 204) _cyrillic.add(_state.font);
      case 'red':
        _color[0] = (number ?? 0) & 255;
      case 'green':
        _color[1] = (number ?? 0) & 255;
      case 'blue':
        _color[2] = (number ?? 0) & 255;
      case 'uc':
        _state.fallbackLength = number ?? 1;
      case 'u':
        _write(String.fromCharCode((number ?? 0x20) & 0xFFFF));
        _toSkip = _state.fallbackLength;
      case 'bin':
        final end = (_at + (number ?? 0)).clamp(_at, _bytes.length);
        if (_isKnownPicture) _picture.add(_bytes.sublist(_at, end));
        _at = end;
      case 'b':
        _restyle(RunLook(bold: isOn));
      case 'i':
        _restyle(RunLook(italic: isOn));
      case 'ul':
        _restyle(RunLook(underline: isOn));
      case 'ulnone':
        _restyle(const RunLook(underline: false));
      case 'strike':
        _restyle(RunLook(strike: isOn));
      case 'fs':
        _restyle(RunLook(size: (number ?? 24) / 2));
      case 'cf':
        _endRun();
        final old = _state.look;
        _state.look = RunLook(
          bold: old.bold,
          italic: old.italic,
          underline: old.underline,
          strike: old.strike,
          size: old.size,
          color: _colors.elementAtOrNull(number ?? 0),
        );
      case 'plain':
        _endRun();
        _state.look = const RunLook(size: 12);
      case _ when _isParagraphWord(name, number):
        break;
      case _ when _isPictureWord(name, number):
        break;
      default:
        if (_signs[name] case final sign?) _write(sign);
    }
  }

  bool _isParagraphWord(String name, int? number) {
    switch (name) {
      case 'pard':
        _align = TextAlign.start;
        _indent = _spaceAfter = 0;
        _isInTable = false;
      case 'ql':
        _align = TextAlign.start;
      case 'qc':
        _align = TextAlign.center;
      case 'qr':
        _align = TextAlign.right;
      case 'qj':
        _align = TextAlign.justify;
      case 'li':
        _indent = ((number ?? 0) / 20).clamp(0, 300).toDouble();
      case 'sa':
        _spaceAfter = ((number ?? 0) / 20).clamp(0, 60).toDouble();
      case 'intbl':
        _isInTable = true;
      case 'par' || 'sect' || 'page':
        if (_state.isSkipped) return true;
        _endRun();
        _endParagraph();
      case 'trowd':
        _edges.clear();
      case 'cellx':
        _edges.add((number ?? 0) / 20);
      case 'cell':
        _endRun();
        _isInTable = true;
        _endParagraph();
        _cells.add(_cell);
        _cell = [];
      case 'row':
        _endRow();
      default:
        return false;
    }
    return true;
  }

  bool _isPictureWord(String name, int? number) {
    switch (name) {
      case 'pict':
        _endRun();
        _state.isPicture = true;
        _picture = BytesBuilder();
        _halfByte = null;
        _isKnownPicture = false;
        _width = _height = 0;
      case 'pngblip' || 'jpegblip':
        _isKnownPicture = true;
      case 'picwgoal':
        _width = (number ?? 0) / 20;
      case 'pichgoal':
        _height = (number ?? 0) / 20;
      default:
        return false;
    }
    return true;
  }

  // --- Runs, paragraphs and tables ---

  void _restyle(RunLook change) {
    _endRun();
    _state.look = _state.look.under(change);
  }

  void _endRun() {
    if (_text.isEmpty) return;
    _pieces.add(_text.toString());
    _looks.add(_state.look);
    _text.clear();
  }

  void _endPicture() {
    if (_state.isSkipped || _width <= 0 || _height <= 0) return;
    // An unknown format has no bytes; the viewer shows its place.
    _images.add(DocImage(_picture.takeBytes(), _width, _height));
  }

  void _endParagraph() {
    final paragraph = DocParagraph(
      StyledParagraph(
        id: '${_count++}',
        pieces: [..._pieces],
        looks: [..._looks],
        align: _align,
        indent: _indent,
        // The Symbol font keeps its signs in the private part of Unicode.
        marker: _marker.toString().trim().replaceAll(
          RegExp('[\uE000-\uF8FF]'),
          '•',
        ),
        emptyLook: _state.look,
      ),
      [..._images],
      _spaceAfter,
    );
    if (_isInTable) {
      _cell.add(paragraph);
    } else {
      _endTable();
      _blocks.add(paragraph);
    }
    _pieces.clear();
    _looks.clear();
    _images.clear();
    _marker.clear();
  }

  void _endRow() {
    if (_cells.isEmpty) return;
    var left = 0.0;
    _blocks.add(
      DocRow([
        for (final (index, blocks) in _cells.indexed)
          DocCell(blocks, () {
            final right = _edges.elementAtOrNull(index) ?? left + 100;
            final width = right - left;
            left = right;
            return width <= 0 ? 1.0 : width;
          }(), null),
      ], isFirst: _blocks.lastOrNull is! DocRow),
    );
    _cells.clear();
  }

  /// A file that is cut in the middle of a table.
  void _endTable() {
    if (_cell.isNotEmpty) _cells.add(_cell);
    _cell = [];
    _endRow();
  }
}
