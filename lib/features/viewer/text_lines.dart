import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'compiled_xml.dart';

const maxTextBytes = 20 * 1024 * 1024;

/// A longer line is shown in parts: laying out one huge line stops the app.
const maxLineLength = 1000;

/// Whether a file of an unknown type can be shown as text. Looks only at the
/// start, so it is quick enough for the screen's thread.
bool isTextFile(String path) {
  try {
    final file = File(path).openSync();
    try {
      final start = file.readSync(8 * 1024);
      if (_isUtf16(start)) return true;
      // Programs, pictures and archives have bytes that no text has.
      return !start.any(
        (byte) =>
            byte < 0x20 && !(byte >= 0x08 && byte <= 0x0D) && byte != 0x1B,
      );
    } finally {
      file.closeSync();
    }
  } on FileSystemException {
    return false;
  }
}

/// Reads and splits the file away from the screen's thread.
Future<List<String>> readLines(String path) => Isolate.run(() async {
  final file = File(path);
  final isLarge = await file.length() > maxTextBytes;
  final bytes = isLarge ? await _start(file) : await file.readAsBytes();
  return splitLines(
    isCompiledXml(bytes) ? readCompiledXml(bytes) : decodeText(bytes),
  );
});

/// The whole lines at the start of a file that is too large to be read.
Future<Uint8List> _start(File file) async {
  final open = await file.open();
  try {
    final bytes = await open.read(maxTextBytes);
    final end = bytes.lastIndexOf(0x0A);
    return end < 0 ? bytes : Uint8List.sublistView(bytes, 0, end);
  } finally {
    await open.close();
  }
}

enum _Coding { utf8, windows1251, utf16Little, utf16Big }

/// What Windows calls "Unicode" begins with this mark.
bool _isUtf16(Uint8List bytes) =>
    bytes.length > 1 &&
    (bytes[0] == 0xFF && bytes[1] == 0xFE ||
        bytes[0] == 0xFE && bytes[1] == 0xFF);

_Coding _codingOf(Uint8List bytes, String asUtf8) {
  if (_isUtf16(bytes)) {
    return bytes[0] == 0xFF ? _Coding.utf16Little : _Coding.utf16Big;
  }
  final unknown = '\uFFFD'.allMatches(asUtf8).length;
  if (unknown == 0) return _Coding.utf8;
  // Among real letters of UTF-8 a few bad bytes are damage. Many of them, or
  // nothing else than them, mean another encoding.
  final hasLetters = asUtf8.codeUnits.any((c) => c > 0x7F && c != 0xFFFD);
  return hasLetters && unknown * 100 <= asUtf8.length
      ? _Coding.utf8
      : _Coding.windows1251;
}

({String text, _Coding coding}) _decode(Uint8List bytes) {
  final asUtf8 = utf8.decode(bytes, allowMalformed: true);
  final coding = _codingOf(bytes, asUtf8);
  return (
    coding: coding,
    text: switch (coding) {
      _Coding.utf8 => asUtf8,
      _Coding.windows1251 => decodeWindows1251(bytes),
      _Coding.utf16Little => _decodeUtf16(bytes, Endian.little),
      _Coding.utf16Big => _decodeUtf16(bytes, Endian.big),
    },
  );
}

/// UTF-8, UTF-16, or Windows-1251 for old Cyrillic files.
String decodeText(Uint8List bytes) => _decode(bytes).text;

String _decodeUtf16(Uint8List bytes, Endian endian) {
  final data = ByteData.sublistView(bytes);
  return String.fromCharCodes([
    for (var i = 2; i + 1 < bytes.length; i += 2) data.getUint16(i, endian),
  ]);
}

Uint8List _encodeUtf16(String text, Endian endian) {
  final data = ByteData(2 + text.length * 2)..setUint16(0, 0xFEFF, endian);
  for (var i = 0; i < text.length; i++) {
    data.setUint16(2 + i * 2, text.codeUnitAt(i), endian);
  }
  return data.buffer.asUint8List();
}

/// The characters for the bytes 0x80–0xBF; from 0xC0 on they are А–я in order.
const _windows1251 =
    'ЂЃ‚ѓ„…†‡€‰Љ‹ЊЌЋЏђ‘’“”•–—\uFFFD™љ›њќћџ'
    '\u00A0ЎўЈ¤Ґ¦§Ё©Є«¬\u00AD®Ї°±Ііґµ¶·ё№є»јЅѕї';

String decodeWindows1251(Uint8List bytes) => String.fromCharCodes([
  for (final byte in bytes)
    if (byte < 0x80)
      byte
    else if (byte < 0xC0)
      _windows1251.codeUnitAt(byte - 0x80)
    else
      byte - 0xC0 + 0x410,
]);

final _bytesOf1251 = {
  for (var byte = 0; byte < 0x100; byte++)
    decodeWindows1251(Uint8List.fromList([byte])).codeUnitAt(0): byte,
};

/// Null when [text] has a letter that the encoding lacks.
Uint8List? _encodeWindows1251(String text) {
  final bytes = Uint8List(text.length);
  for (var i = 0; i < text.length; i++) {
    final byte = _bytesOf1251[text.codeUnitAt(i)];
    if (byte == null) return null;
    bytes[i] = byte;
  }
  return bytes;
}

List<String> splitLines(String text) => [
  for (final line in const LineSplitter().convert(text))
    if (line.length <= maxLineLength) line else ..._parts(line),
];

Iterable<String> _parts(String line) sync* {
  var start = 0;
  while (start < line.length) {
    var end = start + maxLineLength;
    if (end >= line.length) {
      end = line.length;
    } else if (line.codeUnitAt(end) & 0xFC00 == 0xDC00) {
      end--; // Not between the two halves of an emoji.
    }
    yield line.substring(start, end);
    start = end;
  }
}

RegExp searchPattern(String query) =>
    RegExp(RegExp.escape(query), caseSensitive: false, unicode: true);

/// The numbers of the lines that contain [query].
Future<List<int>> findLines(List<String> lines, String query) =>
    Isolate.run(() {
      final pattern = searchPattern(query);
      return [
        for (final (index, line) in lines.indexed)
          if (line.contains(pattern)) index,
      ];
    });

/// Bytes that are no text would be lost when the file is written again.
class DamagedTextException implements Exception {}

/// A text file as it is read for editing, with what an edit must not change.
class _TextFile {
  factory _TextFile(Uint8List bytes) {
    if (isCompiledXml(bytes)) throw DamagedTextException();
    final (:text, :coding) = _decode(bytes);
    if (text.contains('\uFFFD')) throw DamagedTextException();
    final hasMark =
        bytes.length > 2 &&
        bytes[0] == 0xEF &&
        bytes[1] == 0xBB &&
        bytes[2] == 0xBF;
    final lineEnd = text.contains('\r\n') ? '\r\n' : '\n';
    return _TextFile._(text, coding, hasMark, lineEnd);
  }

  const _TextFile._(this.text, this.coding, this.hasMark, this.lineEnd);

  final String text;
  final _Coding coding;

  /// Excel needs the mark at the start to read a CSV as UTF-8.
  final bool hasMark;
  final String lineEnd;

  /// In the encoding of the file. A new letter that Windows-1251 lacks, such as
  /// "ў" in Uzbek words with "қ", needs UTF-8.
  Uint8List encode(String text) => switch (coding) {
    _Coding.utf16Little => _encodeUtf16(text, Endian.little),
    _Coding.utf16Big => _encodeUtf16(text, Endian.big),
    _Coding.windows1251 => _encodeWindows1251(text) ?? utf8.encode(text),
    _Coding.utf8 => Uint8List.fromList([
      if (hasMark) ...[0xEF, 0xBB, 0xBF],
      ...utf8.encode(text),
    ]),
  };
}

/// Throws a [DamagedTextException] when an edit would lose something.
Future<void> checkEditable(String path) => Isolate.run(() async {
  _TextFile(await File(path).readAsBytes());
});

/// The whole text, with "\n" at the end of every line.
Future<String> readForEditing(String path) => Isolate.run(() async {
  final file = _TextFile(await File(path).readAsBytes());
  return const LineSplitter().convert(file.text).join('\n') +
      (_endsWithLineEnd(file.text) ? '\n' : '');
});

bool _endsWithLineEnd(String text) =>
    text.endsWith('\n') || text.endsWith('\r');

/// Writes [text] with the encoding and the line ends of [source].
Future<void> writeText({
  required String source,
  required String target,
  required String text,
}) => Isolate.run(() async {
  final file = _TextFile(await File(source).readAsBytes());
  final lines = text.replaceAll('\n', file.lineEnd);
  await File(target).writeAsBytes(file.encode(lines));
});

/// Writes [source] with some of the lines of [readLines] changed.
Future<void> writeChangedLines({
  required String source,
  required String target,
  required Map<int, String> changes,
}) => Isolate.run(() async {
  final file = _TextFile(await File(source).readAsBytes());
  final result = StringBuffer();
  var index = 0;
  final lines = const LineSplitter().convert(file.text);
  for (final (number, line) in lines.indexed) {
    if (number > 0) result.write(file.lineEnd);
    for (final part in line.length <= maxLineLength ? [line] : _parts(line)) {
      final text = changes[index++] ?? part;
      result.write(text.replaceAll('\n', file.lineEnd));
    }
  }
  if (_endsWithLineEnd(file.text)) result.write(file.lineEnd);
  await File(target).writeAsBytes(file.encode(result.toString()));
});
