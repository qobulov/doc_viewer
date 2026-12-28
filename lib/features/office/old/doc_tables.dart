import 'dart:math';
import 'dart:typed_data';

import '../docx_numbering.dart' show formatNumber;
import 'compound_file.dart';
import 'doc_properties.dart';

/// The styles of a DOC file by their number.
class DocStyles {
  DocStyles(Uint8List bytes) {
    if (bytes.length < 6) return;
    final baseSize = bytes.u16(4);
    var at = 2 + bytes.u16(0);
    while (at + 2 <= bytes.length) {
      final length = bytes.u16(at);
      if (at + 2 + length > bytes.length) break;
      _styles.add(
        length == 0 ? null : _read(bytes.part(at + 2, length), baseSize),
      );
      at += 2 + length;
    }
  }

  final _styles = <_DocStyle?>[];
  final _resolved = <int, ({DocRun run, DocLayout layout})>{};

  static _DocStyle _read(Uint8List bytes, int baseSize) {
    final kind = bytes.u16(2) & 0xF;
    final parts = <Uint8List>[];
    var at = baseSize + 2 + 2 * bytes.u16(baseSize) + 2;
    for (var i = bytes.u16(4) & 0xF; i > 0 && at + 2 <= bytes.length; i--) {
      final length = min(bytes.u16(at), bytes.length - at - 2);
      parts.add(bytes.part(at + 2, length));
      at += 2 + length + length % 2;
    }
    final empty = Uint8List(0);
    final paragraph = kind == 1 ? parts.elementAtOrNull(0) : null;
    return (
      base: bytes.u16(2) >> 4,
      // It begins with the number of the style itself.
      paragraph: paragraph == null || paragraph.length < 2
          ? empty
          : paragraph.part(2, paragraph.length - 2),
      run: parts.elementAtOrNull(kind == 1 ? 1 : 0) ?? empty,
    );
  }

  ({DocRun run, DocLayout layout}) of(int number, [int depth = 0]) {
    final known = _resolved[number];
    if (known != null) return known;
    final style = _styles.elementAtOrNull(number);
    if (style == null || depth > 20) {
      return (run: const DocRun(), layout: const DocLayout());
    }
    final base = of(style.base, depth + 1);
    return _resolved[number] = (
      run: base.run.changedBy(style.run),
      layout: base.layout.changedBy(style.paragraph),
    );
  }
}

typedef _DocStyle = ({int base, Uint8List paragraph, Uint8List run});

typedef _Level = ({int start, int format, String text, int? indent});

/// The bullets and numbers of lists. Ask for the paragraphs in the order of
/// the document.
class DocLists {
  DocLists(Uint8List lists, Uint8List overrides) {
    if (lists.length < 2 || overrides.length < 4) return;
    final levels = <int, List<_Level>>{};
    final count = lists.u16(0);
    var at = 2 + 28 * count;
    for (var i = 0; i < count; i++) {
      final head = 2 + 28 * i;
      final isSimple = lists[head + 26] & 1 != 0;
      final own = levels[lists.u32(head)] = [];
      for (var level = 0; level < (isSimple ? 1 : 9); level++) {
        if (at + 28 > lists.length) return;
        final runLength = lists[at + 24];
        final layoutLength = lists[at + 25];
        final layout = lists.part(at + 28, layoutLength);
        final text = at + 28 + layoutLength + runLength;
        own.add((
          start: lists.i32(at),
          format: lists[at + 4],
          text: lists.utf16(text + 2, lists.u16(text)),
          indent: const DocLayout().changedBy(layout).indent,
        ));
        at = text + 2 + 2 * lists.u16(text);
      }
    }
    for (var i = 0; i < overrides.u32(0); i++) {
      final entry = 4 + 16 * i;
      if (entry + 16 > overrides.length) return;
      final id = overrides.u32(entry);
      // A list with its own settings counts for itself.
      final startsAgain = overrides[entry + 12] != 0;
      _lists.add((
        levels: levels[id] ?? const [],
        id: startsAgain ? -i - 1 : id,
      ));
    }
  }

  final _lists = <({List<_Level> levels, int id})>[];
  final _counts = <int, List<int>>{};

  /// Null when the paragraph is not in a list. The indent is in twips.
  ({String marker, int? indent})? next(DocLayout layout) {
    if (layout.list == 0) return null;
    final list = _lists.elementAtOrNull(layout.list - 1);
    final level = list?.levels.elementAtOrNull(layout.level);
    if (list == null || level == null) return null;
    final counts = _counts.putIfAbsent(list.id, () => List.filled(9, 0));
    counts[layout.level] = max(counts[layout.level] + 1, level.start);
    counts.fillRange(layout.level + 1, 9, 0);
    return (marker: _marker(list.levels, level, counts), indent: level.indent);
  }

  static String _marker(List<_Level> levels, _Level level, List<int> counts) {
    if (level.format == 255) return '';
    // The real sign is often from a symbol font that is not on the phone.
    if (level.format == 23) return '•';
    return [
      for (final code in level.text.codeUnits)
        // The numbers 0 to 8 stand for the number of that level.
        if (code > 8)
          String.fromCharCode(code)
        else
          formatNumber(max(1, counts[code]), switch (levels
              .elementAtOrNull(code)
              ?.format) {
            1 => 'upperRoman',
            2 => 'lowerRoman',
            3 => 'upperLetter',
            4 => 'lowerLetter',
            _ => null,
          }),
    ].join();
  }
}
