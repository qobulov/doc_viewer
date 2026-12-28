import 'dart:math';
import 'dart:isolate';

import 'package:markdown/markdown.dart' as md;

/// A larger file is shown as plain text.
const maxMarkdownBytes = 2 * 1024 * 1024;

class MdRun {
  const MdRun(
    this.text, {
    this.isBold = false,
    this.isItalic = false,
    this.isStruck = false,
    this.isCode = false,
    this.link,
  });

  final String text;
  final bool isBold;
  final bool isItalic;
  final bool isStruck;
  final bool isCode;
  final String? link;

  MdRun _with({bool? bold, bool? italic, bool? struck, String? link}) => MdRun(
    text,
    isBold: bold ?? isBold,
    isItalic: italic ?? isItalic,
    isStruck: struck ?? isStruck,
    isCode: isCode,
    link: link ?? this.link,
  );
}

/// What stands before the first line of a list item.
enum MdMark { none, bullet, number, unchecked, checked }

/// A document is a flat list of these, so that only those on the screen are
/// built.
sealed class MdBlock {
  const MdBlock({this.indent = 0, this.quote = 0});

  /// How deep it is in lists.
  final int indent;

  /// How deep it is in quotes.
  final int quote;

  /// What the search looks at.
  String get text;
}

class MdText extends MdBlock {
  const MdText(
    this.runs, {
    this.level = 0,
    this.mark = MdMark.none,
    this.number = '',
    super.indent,
    super.quote,
  });

  final List<MdRun> runs;

  /// 1 to 6 for a heading.
  final int level;
  final MdMark mark;
  final String number;

  @override
  String get text => [for (final run in runs) run.text].join();
}

class MdCode extends MdBlock {
  const MdCode(this.text, {super.indent, super.quote});

  @override
  final String text;
}

enum MdAlign { start, center, end }

class MdTable extends MdBlock {
  const MdTable(this.rows, this.aligns, {super.indent, super.quote});

  /// The first one is the header.
  final List<List<List<MdRun>>> rows;
  final List<MdAlign> aligns;

  @override
  String get text => [
    for (final row in rows)
      for (final cell in row) [for (final run in cell) run.text].join(),
  ].join('\n');
}

class MdRule extends MdBlock {
  const MdRule({super.indent, super.quote});

  @override
  String get text => '';
}

Future<List<MdBlock>> readMarkdown(List<String> lines) =>
    Isolate.run(() => parseMarkdown(lines.join('\n')));

List<MdBlock> parseMarkdown(String text) {
  final document = md.Document(
    extensionSet: md.ExtensionSet.gitHubFlavored,
    encodeHtml: false,
  );
  final reader = _Reader();
  final (settings, body) = _splitSettings(text);
  if (settings != null) reader.blocks.add(MdCode(settings));
  reader.readAll(document.parse(body), indent: 0, quote: 0);
  return reader.blocks;
}

/// Some tools keep settings between two "---" at the start of the file.
(String?, String) _splitSettings(String text) {
  final match = RegExp(
    r'^---\r?\n(.*?)\r?\n---[ \t]*(\r?\n|$)',
    dotAll: true,
  ).firstMatch(text);
  if (match == null || !match[1]!.contains(':')) return (null, text);
  return (match[1], text.substring(match.end));
}

class _Reader {
  final blocks = <MdBlock>[];

  /// Belongs to the next text.
  MdMark _mark = MdMark.none;
  String _number = '';

  static const _blockTags = {
    'p', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'ul', 'ol', 'li', //
    'blockquote', 'pre', 'table', 'hr', 'section', 'div',
  };

  void readAll(List<md.Node> nodes, {required int indent, required int quote}) {
    // Text of a tight list stands next to the blocks inside the item.
    final loose = <md.Node>[];
    void flush() {
      if (loose.isEmpty) return;
      _addText(_runs(loose), indent: indent, quote: quote);
      loose.clear();
    }

    for (final node in nodes) {
      if (node is md.Element && _blockTags.contains(node.tag)) {
        flush();
        _read(node, indent: indent, quote: quote);
      } else {
        loose.add(node);
      }
    }
    flush();
  }

  void _read(md.Element node, {required int indent, required int quote}) {
    final children = node.children ?? const [];
    switch (node.tag) {
      case 'p':
        _addText(_runs(children), indent: indent, quote: quote);
      case 'h1' || 'h2' || 'h3' || 'h4' || 'h5' || 'h6':
        _addText(
          _runs(children),
          level: int.parse(node.tag[1]),
          indent: indent,
          quote: quote,
        );
      case 'ul' || 'ol':
        _readList(node, indent: indent, quote: quote);
      case 'blockquote':
        readAll(children, indent: indent, quote: quote + 1);
      case 'pre':
        blocks.add(
          MdCode(node.textContent.trimRight(), indent: indent, quote: quote),
        );
      case 'table':
        blocks.addAll(_parts(_table(node, indent, quote)));
      case 'hr':
        blocks.add(MdRule(indent: indent, quote: quote));
      default:
        readAll(children, indent: indent, quote: quote);
    }
  }

  void _readList(md.Element list, {required int indent, required int quote}) {
    var number = int.tryParse(list.attributes['start'] ?? '') ?? 1;
    for (final item in list.children ?? const <md.Node>[]) {
      if (item is! md.Element) continue;
      _mark = list.tag == 'ol' ? MdMark.number : MdMark.bullet;
      _number = '${number++}.';
      final box = _checkbox(item);
      if (box != null) {
        _mark = box.attributes.containsKey('checked')
            ? MdMark.checked
            : MdMark.unchecked;
      }
      final count = blocks.length;
      readAll(item.children ?? const [], indent: indent + 1, quote: quote);
      if (blocks.length == count || _mark != MdMark.none) {
        // An empty item, or one that starts with code or a table.
        blocks.insert(
          count,
          MdText(
            const [],
            mark: _mark,
            number: _number,
            indent: indent + 1,
            quote: quote,
          ),
        );
        _mark = MdMark.none;
      }
    }
  }

  static md.Element? _checkbox(md.Element item) {
    for (final child in item.children ?? const <md.Node>[]) {
      if (child is! md.Element) continue;
      if (child.tag == 'input') return child;
      if (child.tag == 'p') return _checkbox(child);
    }
    return null;
  }

  static const _maxRows = 100;

  /// The list shows only the blocks on the screen, so a long table must not be
  /// one block. Each part has the header.
  Iterable<MdTable> _parts(MdTable table) sync* {
    final rows = table.rows;
    if (rows.length <= _maxRows) {
      yield table;
      return;
    }
    for (var from = 1; from < rows.length; from += _maxRows) {
      final to = min(from + _maxRows, rows.length);
      yield MdTable(
        [rows.first, ...rows.getRange(from, to)],
        table.aligns,
        indent: table.indent,
        quote: table.quote,
      );
    }
  }

  MdTable _table(md.Element table, int indent, int quote) {
    final rows = <List<List<MdRun>>>[];
    var aligns = <MdAlign>[];
    void visit(md.Element node) {
      for (final child in node.children ?? const <md.Node>[]) {
        if (child is! md.Element) continue;
        if (child.tag != 'tr') {
          visit(child);
          continue;
        }
        final cells = [...?child.children?.whereType<md.Element>()];
        rows.add([for (final cell in cells) _runs(cell.children ?? const [])]);
        if (rows.length > 1) continue;
        aligns = [
          for (final cell in cells)
            switch ('${cell.attributes['align']} ${cell.attributes['style']}') {
              final look when look.contains('center') => MdAlign.center,
              final look when look.contains('right') => MdAlign.end,
              _ => MdAlign.start,
            },
        ];
      }
    }

    visit(table);
    return MdTable(rows, aligns, indent: indent, quote: quote);
  }

  void _addText(
    List<MdRun> runs, {
    int level = 0,
    required int indent,
    required int quote,
  }) {
    final trimmed = _trim(runs);
    if (trimmed.isEmpty) return;
    blocks.add(
      MdText(
        trimmed,
        level: level,
        mark: _mark,
        number: _number,
        indent: indent,
        quote: quote,
      ),
    );
    _mark = MdMark.none;
  }

  static List<MdRun> _trim(List<MdRun> runs) {
    final result = [...runs];
    while (result.isNotEmpty && result.first.text.trim().isEmpty) {
      result.removeAt(0);
    }
    while (result.isNotEmpty && result.last.text.trim().isEmpty) {
      result.removeLast();
    }
    if (result.isEmpty) return result;
    final first = result.first;
    result[0] = MdRun(
      first.text.trimLeft(),
      isBold: first.isBold,
      isItalic: first.isItalic,
      isStruck: first.isStruck,
      isCode: first.isCode,
      link: first.link,
    );
    return result;
  }

  // --- Text ---

  List<MdRun> _runs(List<md.Node> nodes) => [
    for (final node in nodes)
      if (node is md.Text)
        ..._plain(node.text)
      else if (node is md.Element)
        ..._element(node),
  ];

  List<MdRun> _element(md.Element node) {
    final children = _runs(node.children ?? const []);
    return switch (node.tag) {
      'strong' => [for (final run in children) run._with(bold: true)],
      'em' => [for (final run in children) run._with(italic: true)],
      'del' => [for (final run in children) run._with(struck: true)],
      'a' => [
        for (final run in children) run._with(link: node.attributes['href']),
      ],
      'code' => [MdRun(node.textContent, isCode: true)],
      'br' => const [MdRun('\n')],
      // The pictures are other files, which the app was not given.
      'img' => [MdRun('[${_nameOf(node)}]', isItalic: true)],
      'input' => const [],
      _ => children,
    };
  }

  static String _nameOf(md.Element picture) {
    final name = picture.attributes['alt'] ?? '';
    return name.isEmpty ? 'picture' : name;
  }

  static final _comment = RegExp('<!--.*?-->', dotAll: true);
  static final _lineBreak = RegExp(r'<br\s*/?>', caseSensitive: false);
  static final _picture = RegExp(
    r'''<img\b[^>]*?\balt=["']([^"']+)["'][^>]*>''',
    caseSensitive: false,
  );
  static final _tag = RegExp('</?[a-zA-Z][^<>]*>');

  /// HTML is not drawn, only its text stays.
  static List<MdRun> _plain(String text) {
    final plain = text
        .replaceAll(_comment, '')
        .replaceAll(RegExp(r'\s*\n\s*'), ' ')
        .replaceAll(_lineBreak, '\n')
        .replaceAllMapped(_picture, (match) => '[${match[1]}]')
        .replaceAll(_tag, '');
    return plain.isEmpty ? const [] : [MdRun(plain)];
  }
}
