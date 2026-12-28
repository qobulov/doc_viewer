import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/painting.dart';
import 'package:xml/xml.dart';

import 'docx_boxes.dart';
import 'docx_numbering.dart';
import 'office_package.dart';
import 'paragraph_text.dart';
import 'styled_text.dart';
import 'theme_colors.dart';

sealed class DocBlock {
  const DocBlock();
}

class DocParagraph extends DocBlock {
  const DocParagraph(this.text, this.images, this.spaceAfter);

  final StyledParagraph text;
  final List<DocImage> images;

  /// In points.
  final double spaceAfter;

  bool get isEmpty =>
      images.isEmpty && text.marker.isEmpty && text.text.trim().isEmpty;

  /// Of one line, in points.
  double get lineHeight => (text.firstLook.size ?? 11) * 1.2 + spaceAfter;
}

/// One row of a table: long tables are shown row by row.
class DocRow extends DocBlock {
  const DocRow(this.cells, {required this.isFirst});

  final List<DocCell> cells;
  final bool isFirst;
}

class DocCell {
  const DocCell(this.blocks, this.width, this.fill);

  final List<DocBlock> blocks;

  /// In points.
  final double width;
  final Color? fill;
}

class DocImage {
  const DocImage(this.bytes, this.width, this.height);

  final Uint8List bytes;

  /// In points.
  final double width;
  final double height;
}

/// Text boxes, each at its place. Together they stand in the text before the
/// paragraph that they belong to.
class DocBoxes extends DocBlock {
  const DocBoxes(this.size, this.boxes);

  /// In points.
  final Size size;

  /// Each covers those before it.
  final List<DocBox> boxes;
}

class DocBox {
  DocBox(PlacedBox box, this.place, this.blocks)
    : fill = box.fill,
      line = box.line,
      lineWidth = box.lineWidth,
      outline = box.outline,
      padding = box.padding,
      vertical = box.vertical;

  /// In points.
  final Rect place;
  final List<DocBlock> blocks;
  final Color? fill;
  final Color? line;
  final double lineWidth;
  final String outline;
  final EdgeInsets padding;

  /// -1 at the top, 0 in the middle, 1 at the bottom.
  final double vertical;
}

/// All paragraphs of a block, also those in its cells and boxes.
Iterable<DocParagraph> paragraphsIn(DocBlock block) => switch (block) {
  DocParagraph() => [block],
  DocRow() => [
    for (final cell in block.cells) ...cell.blocks.expand(paragraphsIn),
  ],
  DocBoxes() => [
    for (final box in block.boxes) ...box.blocks.expand(paragraphsIn),
  ],
};

Future<List<DocBlock>> readDocx(String path) =>
    Isolate.run(() async => _DocxReader(await OfficePackage.open(path)).read());

/// Boxes of paragraphs without text between them.
class _BoxGroup {
  final boxes = <PlacedBox>[];

  /// How far below the first paragraph the next one is, in points.
  double down = 0;

  void add(List<PlacedBox> added) =>
      boxes.addAll(added.map((box) => box.movedDown(down)));

  void clear() {
    boxes.clear();
    down = 0;
  }
}

class _Style {
  const _Style(this.look, this.paragraph, this.numbering);

  final RunLook look;

  /// The paragraph settings, the nearest first.
  final List<XmlElement> paragraph;
  final XmlElement? numbering;
}

class _DocxReader {
  _DocxReader(this._package)
    : _main = _mainPart(_package),
      _numbering = DocxNumbering(_package, _mainPart(_package));

  final OfficePackage _package;
  final String _main;
  final DocxNumbering _numbering;
  late final _images = _package.relations(_main);
  late final _styles = _readStyles();
  late final _numberOf = {
    for (final (index, paragraph) in paragraphsOf(_package.xml(_main)!).indexed)
      paragraph: index,
  };

  static String _mainPart(OfficePackage package) {
    final part = package.related('', 'officeDocument');
    if (part != null && package.xml(part) != null) return part;
    throw const DamagedOfficeFileException('There is no text in the document');
  }

  List<DocBlock> read() {
    final body = _body;
    return body == null ? [] : _blocks(body, width: _boxes.textWidth);
  }

  late final _body = _package.xml(_main)!.rootElement.child('body');
  late final _boxes = DocxBoxes(_themeColors(), _body?.child('sectPr'));

  ThemeColors _themeColors() {
    final theme = _package.related(_main, 'theme');
    return ThemeColors(
      theme == null ? null : _package.xml(theme)?.rootElement,
      null,
    );
  }

  /// The [width] is that of the page, when the blocks stand on it.
  List<DocBlock> _blocks(XmlElement parent, {double? width}) {
    final blocks = <DocBlock>[];
    final group = _BoxGroup();
    void closeGroup() {
      if (group.boxes.isNotEmpty) blocks.add(_boxesOf(group, width));
      group.clear();
    }

    for (final element in parent.childElements) {
      final name = element.name.local;
      if (name != 'p') {
        final inner = switch (name) {
          'tbl' => _table(element),
          'sdt' => switch (element.child('sdtContent')) {
            final content? => _blocks(content, width: width),
            null => const <DocBlock>[],
          },
          'ins' || 'customXml' => _blocks(element, width: width),
          _ => const <DocBlock>[],
        };
        if (inner.isEmpty) continue;
        closeGroup();
        blocks.addAll(inner);
        continue;
      }
      final paragraph = _paragraph(element);
      group.add(_boxes.of(element));
      if (group.boxes.isNotEmpty && paragraph.isEmpty) {
        // Empty lines only make room for the boxes that float over them.
        group.down += paragraph.lineHeight;
        continue;
      }
      closeGroup();
      blocks.add(paragraph);
    }
    closeGroup();
    return blocks;
  }

  DocBoxes _boxesOf(_BoxGroup group, double? width) {
    final boxes = group.boxes.indexed.toList()
      ..sort((a, b) {
        final byLevel = a.$2.level.compareTo(b.$2.level);
        return byLevel != 0 ? byLevel : a.$1.compareTo(b.$1);
      });
    final all = boxes
        .map((box) => box.$2.place)
        .reduce((a, b) => a.expandToInclude(b));
    final left = width == null ? all.left : min(0.0, all.left);
    final right = max(width ?? 0, all.right);
    final corner = Offset(left, all.top);
    return DocBoxes(Size(right - left, all.height), [
      for (final (_, box) in boxes)
        DocBox(box, box.place.shift(-corner), _blocks(box.content)),
    ]);
  }

  // --- Styles ---

  Map<String, XmlElement> _readStyles() {
    final part = _package.related(_main, 'styles');
    final root = part == null ? null : _package.xml(part)?.rootElement;
    return {
      for (final style in root?.childrenNamed('style') ?? const <XmlElement>[])
        style.attribute('styleId') ?? '': style,
      '': ?root?.child('docDefaults'),
    };
  }

  late final String? _defaultStyle = _styles.entries
      .where(
        (entry) =>
            entry.value.attribute('type') == 'paragraph' &&
            entry.value.attribute('default') == '1',
      )
      .firstOrNull
      ?.key;

  final _resolved = <String?, _Style>{};

  _Style _style(String? id, [int depth = 0]) {
    final known = _resolved[id];
    if (known != null) return known;
    final style = id == null || id.isEmpty ? null : _styles[id];
    if (style == null || depth > 20) {
      final defaults = _styles[''];
      return _Style(
        const RunLook(size: 10)
            .under(_look(defaults?.path(['rPrDefault', 'rPr']))),
        [
          ?defaults?.path(['pPrDefault', 'pPr']),
        ],
        null,
      );
    }
    final base = _style(style.child('basedOn')?.attribute('val'), depth + 1);
    final paragraph = style.child('pPr');
    return _resolved[id] = _Style(base.look.under(_look(style.child('rPr'))), [
      ?paragraph,
      ...base.paragraph,
    ], paragraph?.child('numPr') ?? base.numbering);
  }

  static bool? _flag(XmlElement? element) {
    if (element == null) return null;
    return !const {
      '0',
      'false',
      'none',
      'off',
    }.contains(element.attribute('val'));
  }

  static RunLook _look(XmlElement? properties) {
    if (properties == null) return const RunLook();
    final size = properties.child('sz')?.number('val');
    return RunLook(
      bold: _flag(properties.child('b')),
      italic: _flag(properties.child('i')),
      underline: _flag(properties.child('u')),
      strike: _flag(properties.child('strike')),
      size: size == null ? null : size / 2,
      color: parseHexColor(properties.child('color')?.attribute('val')),
    );
  }

  // --- Paragraphs ---

  DocParagraph _paragraph(XmlElement paragraph) {
    final properties = paragraph.child('pPr');
    final style = _style(
      properties?.child('pStyle')?.attribute('val') ?? _defaultStyle,
    );
    final settings = [?properties, ...style.paragraph];
    XmlElement? setting(String name, String attribute) {
      for (final set in settings) {
        final element = set.child(name);
        if (element?.attribute(attribute) != null) return element;
      }
      return null;
    }

    final item = _numbering.next(properties?.child('numPr') ?? style.numbering);
    final left =
        setting('ind', 'left')?.number('left') ??
        setting('ind', 'start')?.number('start') ??
        item?.indent ??
        0;
    final after = setting('spacing', 'after')?.number('after') ?? 0;
    final nodes = textNodes(paragraph);
    return DocParagraph(
      StyledParagraph(
        id: paragraphId(_main, _numberOf[paragraph]!),
        pieces: [for (final node in nodes) nodeText(node)],
        looks: [for (final node in nodes) _lookOf(node, paragraph, style.look)],
        emptyLook: style.look.under(_look(paragraph.path(['pPr', 'rPr']))),
        align: switch (setting('jc', 'val')?.attribute('val')) {
          'center' => TextAlign.center,
          'right' || 'end' => TextAlign.right,
          'both' => TextAlign.justify,
          _ => TextAlign.start,
        },
        indent: (left / 20).clamp(0, 120).toDouble(),
        marker: item?.marker ?? '',
      ),
      _imagesIn(paragraph),
      (after / 20).clamp(0, 24).toDouble(),
    );
  }

  RunLook _lookOf(XmlElement node, XmlElement paragraph, RunLook base) {
    final run = node.parentElement;
    if (run == null || run == paragraph) return base;
    final properties = run.child('rPr');
    final styleId = properties?.child('rStyle')?.attribute('val');
    final named = styleId == null ? null : _styles[styleId]?.child('rPr');
    return base.under(_look(named)).under(_look(properties));
  }

  List<DocImage> _imagesIn(XmlElement paragraph) {
    final images = <DocImage>[];
    for (final drawing in ownElements(paragraph, const {'drawing'})) {
      final id = ownElements(drawing, const {'blip'}).firstOrNull;
      final bytes = _package.bytes(_images[id?.attribute('embed')] ?? '');
      if (bytes == null) continue;
      final extent = drawing.descendantsNamed('extent').firstOrNull;
      images.add(
        DocImage(
          bytes,
          (extent?.number('cx') ?? 2540000) / 12700,
          (extent?.number('cy') ?? 2540000) / 12700,
        ),
      );
    }
    return images;
  }

  // --- Tables ---

  List<DocBlock> _table(XmlElement table) {
    final grid = [
      for (final column
          in table.child('tblGrid')?.childrenNamed('gridCol') ??
              const <XmlElement>[])
        (column.number('w') ?? 1440) / 20,
    ];
    return [
      for (final (index, row) in table.childrenNamed('tr').indexed)
        DocRow(_cells(row, grid), isFirst: index == 0),
    ];
  }

  List<DocCell> _cells(XmlElement row, List<double> grid) {
    final cells = <DocCell>[];
    var column = 0;
    for (final cell in row.childrenNamed('tc')) {
      final properties = cell.child('tcPr');
      final span = properties?.child('gridSpan')?.number('val') ?? 1;
      final widths = grid.skip(column).take(span);
      column += span;
      cells.add(
        DocCell(
          _blocks(cell),
          widths.isEmpty ? 72.0 * span : widths.fold(0, (a, b) => a + b),
          parseHexColor(properties?.child('shd')?.attribute('fill')),
        ),
      );
    }
    return cells;
  }
}
