import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/painting.dart';
import 'package:xml/xml.dart';

import '../docx_reader.dart';
import '../office_package.dart';
import '../styled_text.dart';
import 'odf_styles.dart';

/// Reads a text document of LibreOffice into what the viewer of DOCX shows.
Future<List<DocBlock>> readOdt(String path) => Isolate.run(() async {
  final package = await OfficePackage.open(path, proof: 'content.xml');
  final body = package.xml('content.xml')!.rootElement.path(const [
    'body',
    'text',
  ]);
  if (body == null) {
    throw const DamagedOfficeFileException('There is no text');
  }
  return OdfText(package, OdfStyles(package)).blocks(body);
});

/// The texts of any OpenDocument file: paragraphs, lists and tables.
class OdfText {
  OdfText(this._package, this._styles);

  final OfficePackage _package;
  final OdfStyles _styles;
  int _count = 0;

  /// The numbers of the lists around the current paragraph.
  final _numbers = <int>[];
  final _listStyles = <String?>[];

  List<DocBlock> blocks(XmlElement parent, {RunLook base = const RunLook()}) {
    final result = <DocBlock>[];
    for (final element in parent.childElements) {
      switch (element.name.local) {
        case 'p' || 'h':
          result.add(paragraph(element, base: base));
        case 'list':
          result.addAll(_list(element, base));
        case 'table':
          result.addAll(_table(element));
        case 'section' || 'table-of-content' || 'index-body' || 'index-title':
          result.addAll(blocks(element, base: base));
        case 'frame':
          if (_picture(element) case final image?) {
            result.add(DocParagraph(_empty(), [image], 0));
          }
      }
    }
    return result;
  }

  StyledParagraph _empty() =>
      const StyledParagraph(id: null, pieces: [], looks: []);

  // --- Paragraphs ---

  DocParagraph paragraph(XmlElement element, {RunLook base = const RunLook()}) {
    final style = element.attribute('style-name');
    final look = base.under(_styles.look('paragraph', style));
    final run = _Run();
    _inline(element, look, run);
    final margin = _styles.setting(
      'paragraph',
      style,
      'paragraph-properties',
      'margin-left',
    );
    final after = _styles.setting(
      'paragraph',
      style,
      'paragraph-properties',
      'margin-bottom',
    );
    return DocParagraph(
      StyledParagraph(
        id: '${_count++}',
        pieces: run.pieces,
        looks: run.looks,
        align: _styles.align('paragraph', style),
        indent: (odfLength(margin) ?? 0).clamp(0, 300) + 18.0 * _numbers.length,
        emptyLook: look,
      ),
      run.images,
      (odfLength(after) ?? 0).clamp(0, 60).toDouble(),
    );
  }

  void _inline(XmlElement parent, RunLook look, _Run run) {
    for (final node in parent.children) {
      if (node is XmlText || node is XmlCDATA) {
        run.add(node.value!.replaceAll(RegExp(r'[ \t\r\n]+'), ' '), look);
      }
      if (node is! XmlElement) continue;
      switch (node.name.local) {
        case 'span':
          final style = _styles.look('text', node.attribute('style-name'));
          _inline(node, look.under(style), run);
        case 'a' || 'ruby' || 'ruby-base' || 'meta' || 'date' || 'time':
          _inline(node, look, run);
        case 'page-number' ||
            'page-count' ||
            'sequence' ||
            'title' ||
            'file-name':
          _inline(node, look, run);
        case 's':
          run.add(' ' * (node.number('c') ?? 1).clamp(1, 1000), look);
        case 'tab':
          run.add('\t', look);
        case 'line-break':
          run.add('\n', look);
        case 'frame':
          if (_picture(node) case final image?) run.images.add(image);
      }
    }
  }

  DocImage? _picture(XmlElement frame) {
    final link = frame.child('image')?.attribute('href');
    if (link == null) return null;
    final width = odfLength(frame.attribute('width')) ?? 0;
    final height = odfLength(frame.attribute('height')) ?? 0;
    if (width <= 0 || height <= 0) return null;
    return DocImage(imageAt(link) ?? Uint8List(0), width, height);
  }

  Uint8List? imageAt(String link) =>
      _package.bytes(link.startsWith('./') ? link.substring(2) : link);

  // --- Lists ---

  List<DocBlock> _list(XmlElement list, RunLook base) {
    _listStyles.add(list.attribute('style-name') ?? _listStyles.lastOrNull);
    _numbers.add(0);
    final result = <DocBlock>[];
    for (final item in list.childElements) {
      final isItem = item.name.local == 'list-item';
      if (!isItem && item.name.local != 'list-header') continue;
      if (isItem) {
        _numbers.last = item.number('start-value') ?? _numbers.last + 1;
      }
      final inside = blocks(item, base: base);
      final first = inside.firstOrNull;
      // The sign stands before the first text only.
      if (isItem && first is DocParagraph && first.text.marker.isEmpty) {
        inside[0] = DocParagraph(
          _marked(first.text),
          first.images,
          first.spaceAfter,
        );
      }
      result.addAll(inside);
    }
    _numbers.removeLast();
    _listStyles.removeLast();
    return result;
  }

  StyledParagraph _marked(StyledParagraph text) => StyledParagraph(
    id: text.id,
    pieces: text.pieces,
    looks: text.looks,
    align: text.align,
    indent: text.indent,
    marker: _marker(),
    emptyLook: text.emptyLook,
  );

  String _marker() {
    final level = _styles
        .named('list-style', _listStyles.last)
        ?.childElements
        .where((other) => other.number('level') == _numbers.length)
        .firstOrNull;
    if (level == null || level.name.local != 'list-level-style-number') {
      return '•';
    }
    final number = _numbers.last;
    final text = switch (level.attribute('num-format')) {
      'a' => String.fromCharCode(0x60 + (number - 1) % 26 + 1),
      'A' => String.fromCharCode(0x40 + (number - 1) % 26 + 1),
      '' || null => '',
      _ => '$number',
    };
    return '${level.attribute('num-prefix') ?? ''}$text'
        '${level.attribute('num-suffix') ?? ''}';
  }

  // --- Tables ---

  Iterable<XmlElement> _rows(XmlElement table) sync* {
    for (final element in table.childElements) {
      switch (element.name.local) {
        case 'table-row':
          yield element;
        case 'table-header-rows' || 'table-rows' || 'table-row-group':
          yield* _rows(element);
      }
    }
  }

  List<double> columnWidths(XmlElement table) => [
    for (final column in table.descendantsNamed('table-column'))
      for (
        var i = 0;
        i < (column.number('number-columns-repeated') ?? 1).clamp(1, 100);
        i++
      )
        odfLength(
              _styles.setting(
                'table-column',
                column.attribute('style-name'),
                'table-column-properties',
                'column-width',
              ),
            ) ??
            80,
  ];

  Color? cellFill(XmlElement cell) => odfColor(
    _styles.setting(
      'table-cell',
      cell.attribute('style-name'),
      'table-cell-properties',
      'background-color',
    ),
  );

  List<DocRow> _table(XmlElement table) {
    final widths = columnWidths(table);
    final result = <DocRow>[];
    for (final row in _rows(table)) {
      final cells = <DocCell>[];
      var column = 0;
      for (final cell in row.childrenNamed('table-cell')) {
        final span = cell.number('number-columns-spanned') ?? 1;
        cells.add(
          DocCell(
            blocks(cell),
            widths.skip(column).take(span).fold(0, (a, b) => a + b),
            cellFill(cell),
          ),
        );
        column += span;
      }
      if (cells.isNotEmpty) result.add(DocRow(cells, isFirst: result.isEmpty));
    }
    return result;
  }
}

class _Run {
  final pieces = <String>[];
  final looks = <RunLook>[];
  final images = <DocImage>[];

  void add(String text, RunLook look) {
    if (text.isEmpty) return;
    // Spaces at the start of a paragraph and after another are not shown.
    final before = pieces.lastOrNull;
    final isAfterSpace =
        before == null || before.endsWith(' ') || before.endsWith('\n');
    final shown = text.startsWith(' ') && text.length > 1 && isAfterSpace
        ? text.substring(1)
        : text;
    pieces.add(shown);
    looks.add(look);
  }
}
