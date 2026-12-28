import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import '../docx_reader.dart';
import '../office_package.dart';
import '../open/rtf_reader.dart';
import '../styled_text.dart';
import 'compound_file.dart';
import 'doc_drawings.dart';
import 'doc_properties.dart';
import 'doc_tables.dart';

/// Reads a document of Word 97 to 2003 into what the viewer of DOCX shows.
Future<List<DocBlock>> readDoc(String path) async {
  final blocks = await Isolate.run(() async {
    final bytes = await File(path).readAsBytes();
    if (CompoundFile.isCompoundFile(bytes)) {
      return DocReader(CompoundFile(bytes)).read();
    }
    // Accounting programs save RTF under this name.
    return String.fromCharCodes(bytes.take(5)) == r'{\rtf'
        ? RtfReader(bytes).read()
        : null;
  });
  // Many programs give the old name to a new file.
  return blocks ?? await readDocx(path);
}

/// A part of the text that is stored in one piece.
typedef _Piece = ({int start, int end, int place, bool isWide});

/// Bytes of the file from [start] to [end] with the same settings.
typedef _Span = ({int start, int end, Uint8List properties});

/// Finds the span around a place; the places are asked for mostly in order.
class _Spans {
  _Spans(this._spans);

  final List<_Span> _spans;
  int _last = 0;

  _Span? at(int place) {
    if (_spans.isEmpty) return null;
    if (!_holds(_last, place)) {
      _last = _holds(_last + 1, place) ? _last + 1 : _find(place);
    }
    return _holds(_last, place) ? _spans[_last] : null;
  }

  bool _holds(int index, int place) =>
      index < _spans.length &&
      _spans[index].start <= place &&
      place < _spans[index].end;

  int _find(int place) {
    var low = 0, high = _spans.length - 1;
    while (low < high) {
      final middle = (low + high + 1) ~/ 2;
      _spans[middle].start <= place ? low = middle : high = middle - 1;
    }
    return low;
  }
}

class DocReader {
  DocReader(CompoundFile file)
    : _document = file.stream('WordDocument') ?? Uint8List(0),
      _data = file.stream('Data') ?? Uint8List(0) {
    if (_document.length < 0x200 || _document.u16(0) != 0xA5EC) {
      throw const DamagedOfficeFileException('There is no text');
    }
    final flags = _document.u16(10);
    if (flags & 0x100 != 0) {
      throw const DamagedOfficeFileException('Protected with a password');
    }
    if (_document.u16(2) < 0xC1) {
      throw const DamagedOfficeFileException('Older than Word 97');
    }
    _table =
        file.stream(flags & 0x200 != 0 ? '1Table' : '0Table') ?? Uint8List(0);
  }

  final Uint8List _document;
  final Uint8List _data;
  late final Uint8List _table;

  late final _styles = DocStyles(_part(1));
  // The levels of the lists follow the part, not counted in its length.
  late final _lists = DocLists(_part(73, toEnd: true), _part(74));
  late final _runs = _Spans(_spans(_part(12), isParagraph: false));
  late final _layouts = _Spans(_spans(_part(13), isParagraph: true));
  late final _floating = floatingPictures(
    drawings: _part(50),
    anchors: _part(40),
    document: _document,
  );
  int _paragraphs = 0;

  /// A part of the table stream by its number in the file header.
  Uint8List _part(int number, {bool toEnd = false}) {
    final start = _document.u32(0x9A + 8 * number);
    final length = _document.u32(0x9E + 8 * number);
    if (length == 0 || start + length > _table.length) return Uint8List(0);
    return _table.part(start, toEnd ? _table.length - start : length);
  }

  // --- Where text and settings are ---

  List<_Piece> _pieces() {
    final bytes = _part(33);
    var at = 0;
    while (at + 5 <= bytes.length && bytes[at] == 1) {
      at += 3 + bytes.u16(at + 1);
    }
    if (at + 5 > bytes.length || bytes[at] != 2) {
      throw const DamagedOfficeFileException('The text cannot be found');
    }
    final list = bytes.part(at + 5, bytes.u32(at + 1));
    final count = (list.length - 4) ~/ 12;
    final length = _document.u32(0x4C);
    return [
      for (var i = 0; i < count; i++)
        if (list.u32(4 * i) < length)
          _piece(
            list.u32(4 * i),
            min(list.u32(4 * i + 4), length),
            list.u32(4 * (count + 1) + 8 * i + 2),
          ),
    ];
  }

  static _Piece _piece(int start, int end, int place) {
    final isWide = place & 0x40000000 == 0;
    final offset = place & 0x3FFFFFFF;
    return (
      start: start,
      end: end,
      place: isWide ? offset : offset ~/ 2,
      isWide: isWide,
    );
  }

  /// The settings are on pages of 512 bytes in the document stream.
  List<_Span> _spans(Uint8List index, {required bool isParagraph}) {
    final spans = <_Span>[];
    final count = (index.length - 4) ~/ 8;
    for (var i = 0; i < count; i++) {
      final start = (index.u32(4 * (count + 1) + 4 * i) & 0x3FFFFF) * 512;
      if (start + 512 > _document.length) continue;
      final page = _document.part(start, 512);
      final runs = page[511];
      final entrySize = isParagraph ? 13 : 1;
      if (4 * (runs + 1) + entrySize * runs > 511) continue;
      for (var j = 0; j < runs; j++) {
        spans.add((
          start: page.u32(4 * j),
          end: page.u32(4 * j + 4),
          properties: _settings(
            page,
            2 * page[4 * (runs + 1) + entrySize * j],
            isParagraph,
          ),
        ));
      }
    }
    return spans..sort((a, b) => a.start.compareTo(b.start));
  }

  static Uint8List _settings(Uint8List page, int at, bool isParagraph) {
    if (at == 0) return Uint8List(0);
    var start = at + 1;
    var length = page[at];
    if (isParagraph) {
      if (length == 0) {
        length = 2 * page[start++];
      } else {
        length = 2 * length - 1;
      }
    }
    return page.part(start, min(length, 511 - start));
  }

  // --- The text ---

  static const _picture = 0x01;
  static const _cellEnd = 0x07;
  static const _anchor = 0x08;
  static const _paragraphEnd = 0x0D;

  List<DocBlock> read() {
    final builder = _BlockBuilder();
    var open = _OpenParagraph();
    for (final piece in _pieces()) {
      final size = piece.isWide ? 2 : 1;
      for (var i = 0; i < piece.end - piece.start; i++) {
        final place = piece.place + size * i;
        if (place + size > _document.length) break;
        final code = piece.isWide
            ? _document.u16(place)
            : _windows1252(_document[place]);
        switch (code) {
          case _paragraphEnd || _cellEnd || 0x0C:
            _close(open, place, builder, isCellEnd: code == _cellEnd);
            open = _OpenParagraph();
          default:
            _add(open, code, place, piece.start + i);
        }
      }
    }
    return builder.finish();
  }

  void _add(_OpenParagraph open, int code, int place, int position) {
    final layout = open.layout ??= _layoutAt(place);
    final span = _runs.at(place);
    if (open.runs.isEmpty || !identical(open.properties, span?.properties)) {
      open.properties = span?.properties;
      open.runs.add((
        run: _runOf(span?.properties, layout.style),
        text: StringBuffer(),
      ));
    }
    final (:run, :text) = open.runs.last;
    switch (code) {
      // A field: its instruction, then the result that is shown.
      case 0x13:
        open.fields.add(false);
      case 0x14:
        if (open.fields.isNotEmpty) open.fields.last = true;
      case 0x15:
        if (open.fields.isNotEmpty) open.fields.removeLast();
      case _ when run.isHidden || open.fields.contains(false):
        break;
      case _picture:
        final image = run.picture == null
            ? null
            : inlinePicture(_data, run.picture!);
        if (image != null) open.images.add(image);
      case _anchor:
        open.images.addAll(_floating[position] ?? const []);
      case 0x0B || 0x0E:
        text.write('\n');
      case 0x1E:
        text.write('\u2011');
      case 0x09 || >= 0x20:
        text.writeCharCode(code);
    }
  }

  DocRun _runOf(Uint8List? properties, int style) {
    final base = _styles.of(style).run;
    final all = DocRun(look: const RunLook(size: 10).under(base.look));
    return properties == null
        ? all
        : all.changedBy(properties, (style) => _styles.of(style).run.look);
  }

  ({int style, DocLayout layout}) _layoutAt(int place) {
    final properties = _layouts.at(place)?.properties;
    if (properties == null || properties.length < 2) {
      return (style: 0, layout: _styles.of(0).layout);
    }
    final style = properties.u16(0);
    var layout = _styles.of(style).layout;
    final own = properties.part(2, properties.length - 2);
    // Settings that are too long for a page are in the data stream.
    for (final (:code, :value) in readProperties(own)) {
      if (code != DocCode.farProperties) continue;
      final at = value.u32(0);
      if (at + 2 <= _data.length && at + 2 + _data.u16(at) <= _data.length) {
        layout = layout.changedBy(_data.part(at + 2, _data.u16(at)));
      }
    }
    return (style: style, layout: layout.changedBy(own));
  }

  void _close(
    _OpenParagraph open,
    int place,
    _BlockBuilder builder, {
    required bool isCellEnd,
  }) {
    final (:style, :layout) = open.layout ?? _layoutAt(place);
    if (layout.isRowEnd && layout.depth <= 1) return builder.endRow(layout);
    final item = _lists.next(layout);
    final runs = open.runs.where((run) => run.text.isNotEmpty);
    builder.add(
      DocParagraph(
        StyledParagraph(
          id: 'doc#${_paragraphs++}',
          pieces: [for (final run in runs) '${run.text}'],
          looks: [for (final run in runs) run.run.look],
          align: layout.align,
          emptyLook: _runOf(_runs.at(place)?.properties, style).look,
          indent: ((layout.indent ?? item?.indent ?? 0) / 20)
              .clamp(0, 120)
              .toDouble(),
          marker: item?.marker ?? '',
        ),
        open.images,
        (layout.spaceAfter / 20).clamp(0, 24).toDouble(),
      ),
      isInTable: layout.inTable,
      isCellEnd: isCellEnd,
    );
  }
}

class _OpenParagraph {
  ({int style, DocLayout layout})? layout;
  Uint8List? properties;
  final runs = <({DocRun run, StringBuffer text})>[];
  final images = <DocImage>[];

  /// For each open field, whether its result has begun.
  final fields = <bool>[];
}

/// Puts the paragraphs between the marks of a table into its cells.
class _BlockBuilder {
  final _blocks = <DocBlock>[];
  final _cells = <List<DocBlock>>[];
  var _cell = <DocBlock>[];

  void add(
    DocParagraph paragraph, {
    required bool isInTable,
    required bool isCellEnd,
  }) {
    if (!isInTable) {
      _flush();
      _blocks.add(paragraph);
      return;
    }
    _cell.add(paragraph);
    if (!isCellEnd) return;
    _cells.add(_cell);
    _cell = [];
  }

  void endRow(DocLayout layout) {
    final columns = layout.row ?? const [];
    final cells = <DocCell>[];
    for (final (index, blocks) in _cells.indexed) {
      final column = columns.elementAtOrNull(index);
      final width = column?.width ?? 72;
      if (cells.isNotEmpty && (column?.isCovered ?? false)) {
        final left = cells.removeLast();
        cells.add(DocCell(left.blocks, left.width + width, left.fill));
      } else {
        cells.add(DocCell(blocks, width, layout.fills.elementAtOrNull(index)));
      }
    }
    if (cells.isNotEmpty) {
      _blocks.add(DocRow(cells, isFirst: _blocks.lastOrNull is! DocRow));
    }
    _cells.clear();
  }

  /// Text whose row has no end, in a damaged file.
  void _flush() {
    for (final blocks in _cells) {
      _blocks.addAll(blocks);
    }
    _blocks.addAll(_cell);
    _cells.clear();
    _cell = [];
  }

  List<DocBlock> finish() {
    _flush();
    return _blocks;
  }
}

const _cp1252 = '€\u0081‚ƒ„…†‡ˆ‰Š‹Œ\u008DŽ\u008F\u0090‘’“”•–—˜™š›œ\u009DžŸ';

int _windows1252(int byte) =>
    byte >= 0x80 && byte < 0xA0 ? _cp1252.codeUnitAt(byte - 0x80) : byte;
