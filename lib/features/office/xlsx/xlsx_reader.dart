import 'dart:isolate';
import 'dart:math';

import 'package:flutter/painting.dart';
import 'package:xml/xml.dart';

import '../office_package.dart';
import '../styled_text.dart';
import 'cell_format.dart';
import 'cell_reference.dart';
import 'workbook.dart';

Future<Workbook> readXlsx(String path) =>
    Isolate.run(() async => readWorkbook(await OfficePackage.open(path)));

String workbookPart(OfficePackage package) {
  final part = package.related('', 'officeDocument');
  if (part != null && package.xml(part) != null) return part;
  throw const DamagedOfficeFileException('There are no sheets');
}

Workbook readWorkbook(OfficePackage package) {
  final main = workbookPart(package);
  final root = package.xml(main)!.rootElement;
  final parts = package.relations(main);
  final texts = _sharedTexts(package, main);
  return Workbook(
    [
      for (final sheet
          in root.child('sheets')?.childElements ?? const <XmlElement>[])
        // Chart sheets have no cells.
        if (package.xml(parts[sheet.attribute('id')] ?? '') case final document?
            when document.rootElement.name.local == 'worksheet')
          _SheetReader(texts).read(
            name: sheet.getAttribute('name') ?? '',
            part: parts[sheet.attribute('id')]!,
            root: document.rootElement,
            isHidden: (sheet.getAttribute('state') ?? 'visible') != 'visible',
          ),
    ],
    _StyleReader(package, main).read(),
    startsIn1904: const {
      '1',
      'true',
    }.contains(root.child('workbookPr')?.attribute('date1904')),
  );
}

List<String> _sharedTexts(OfficePackage package, String main) {
  final part = package.related(main, 'sharedStrings');
  final root = part == null ? null : package.xml(part)?.rootElement;
  return [
    for (final item in root?.childrenNamed('si') ?? const <XmlElement>[])
      _richText(item),
  ];
}

/// The text of "si" or "is", without the reading aids of Japanese.
String _richText(XmlElement item) => [
  for (final part in item.childElements)
    if (part.name.local == 't')
      part.innerText
    else if (part.name.local == 'r')
      part.child('t')?.innerText ?? '',
].join();

/// The cell elements of a sheet with their places. Programs may leave out the
/// names of rows and cells that follow each other.
Iterable<({int row, int column, XmlElement cell})> cellElements(
  XmlElement sheet,
) sync* {
  var row = -1;
  for (final rowElement
      in sheet.child('sheetData')?.childrenNamed('row') ??
          const <XmlElement>[]) {
    row = (rowElement.number('r') ?? row + 2) - 1;
    var column = -1;
    for (final cell in rowElement.childrenNamed('c')) {
      final place = parseCellName(cell.getAttribute('r') ?? '');
      column = place?.column ?? column + 1;
      yield (row: row, column: column, cell: cell);
    }
  }
}

CellRange? parseRange(String text) {
  final corners = text.split(':');
  final first = parseCellName(corners.first);
  final last = parseCellName(corners.last);
  if (first == null || last == null) return null;
  return (
    top: first.row,
    left: first.column,
    bottom: last.row,
    right: last.column,
  );
}

class _SheetReader {
  _SheetReader(this._texts);

  final List<String> _texts;
  final _cells = <int, Cell>{};
  final _shared = <String, ({int row, int column, String formula})>{};
  final _arrays = <CellRange>[];

  Sheet read({
    required String name,
    required String part,
    required XmlElement root,
    required bool isHidden,
  }) {
    var rows = 0;
    var columns = 0;
    for (final (:row, :column, :cell) in cellElements(root)) {
      final read = _cell(row, column, cell);
      _cells[Sheet.key(row, column)] = read;
      if (read.value == null && read.formula == null) continue;
      rows = max(rows, row + 1);
      columns = max(columns, column + 1);
    }
    return Sheet(
      name: name,
      part: part,
      cells: _cells,
      rowCount: rows,
      columnCount: columns,
      columnWidths: _widths(root),
      columnStyles: _columnStyles(root),
      rowStyles: _rowStyles(root),
      frozenRows: _frozen(root, 'ySplit'),
      frozenColumns: _frozen(root, 'xSplit'),
      merged: [
        for (final merge
            in root.child('mergeCells')?.childElements ?? const <XmlElement>[])
          ?parseRange(merge.getAttribute('ref') ?? ''),
      ],
      isHidden: isHidden,
    );
  }

  Cell _cell(int row, int column, XmlElement cell) => Cell(
    formula: _formula(row, column, cell.child('f')),
    value: _value(cell),
    style: cell.number('s') ?? 0,
    isLocked: _arrays.any(
      (range) =>
          row >= range.top &&
          row <= range.bottom &&
          column >= range.left &&
          column <= range.right,
    ),
  );

  Object? _value(XmlElement cell) {
    final type = cell.getAttribute('t');
    if (type == 'inlineStr') {
      final text = cell.child('is');
      return text == null ? null : _richText(text);
    }
    final text = cell.child('v')?.innerText;
    if (text == null) return null;
    return switch (type) {
      's' => _texts.elementAtOrNull(int.tryParse(text) ?? -1),
      'str' || 'd' => text,
      'b' => text == '1' || text == 'true',
      'e' => CellError(text),
      _ => num.tryParse(text),
    };
  }

  String? _formula(int row, int column, XmlElement? element) {
    if (element == null) return null;
    final text = element.innerText;
    switch (element.getAttribute('t')) {
      case 'array' || 'dataTable':
        final range = parseRange(element.getAttribute('ref') ?? '');
        if (range != null) _arrays.add(range);
        return text;
      case 'shared':
        final id = element.getAttribute('si') ?? '';
        if (text.isNotEmpty) {
          _shared[id] = (row: row, column: column, formula: text);
          return text;
        }
        final first = _shared[id];
        return first == null
            ? null
            : moveFormula(
                first.formula,
                row - first.row,
                column - first.column,
              );
    }
    return text.isEmpty ? null : text;
  }

  /// The settings of columns, with the number of each column they are for.
  static Iterable<(int, XmlElement)> _columns(XmlElement root) sync* {
    for (final column
        in root.child('cols')?.childElements ?? const <XmlElement>[]) {
      final first = column.number('min');
      final last = column.number('max');
      if (first == null || last == null) continue;
      // Settings for "all other columns" go to the last possible one.
      for (var i = first; i <= min(last, first + 500); i++) {
        yield (i - 1, column);
      }
    }
  }

  static Map<int, double> _widths(XmlElement root) => {
    for (final (index, column) in _columns(root))
      if (double.tryParse(column.getAttribute('width') ?? '') case final width?)
        index: column.getAttribute('hidden') == '1' ? 0 : width,
  };

  static Map<int, int> _columnStyles(XmlElement root) => {
    for (final (index, column) in _columns(root))
      index: ?column.number('style'),
  };

  static Map<int, int> _rowStyles(XmlElement root) {
    final styles = <int, int>{};
    var row = -1;
    for (final element
        in root.child('sheetData')?.childrenNamed('row') ??
            const <XmlElement>[]) {
      row = (element.number('r') ?? row + 2) - 1;
      final isOwn = const {
        '1',
        'true',
      }.contains(element.getAttribute('customFormat'));
      if (element.number('s') case final style? when isOwn) styles[row] = style;
    }
    return styles;
  }

  static int _frozen(XmlElement root, String split) {
    final pane = root.path(['sheetViews', 'sheetView', 'pane']);
    // Without it the number is a place on the screen, not a count.
    if (!(pane?.getAttribute('state')?.startsWith('frozen') ?? false)) return 0;
    return double.tryParse(pane!.getAttribute(split) ?? '')?.toInt() ?? 0;
  }
}

class _StyleReader {
  _StyleReader(OfficePackage package, String main)
    : _root = _rootOf(package, package.related(main, 'styles')),
      _theme = _themeColors(_rootOf(package, package.related(main, 'theme')));

  final XmlElement? _root;

  /// In the order that the numbers in a style file refer to.
  final List<Color?> _theme;

  static XmlElement? _rootOf(OfficePackage package, String? part) =>
      part == null ? null : package.xml(part)?.rootElement;

  static List<Color?> _themeColors(XmlElement? root) {
    final scheme = root?.path(['themeElements', 'clrScheme']);
    return [
      for (final name in const [
        'lt1', 'dk1', 'lt2', 'dk2', 'accent1', 'accent2', //
        'accent3', 'accent4', 'accent5', 'accent6',
      ])
        _themeColor(scheme?.child(name)?.childElements.firstOrNull),
    ];
  }

  static Color? _themeColor(XmlElement? color) =>
      parseHexColor(color?.attribute('lastClr') ?? color?.attribute('val'));

  List<CellStyle> read() {
    final patterns = {
      for (final format in _list('numFmts'))
        format.number('numFmtId'): format.getAttribute('formatCode'),
    };
    final fonts = _list('fonts');
    final fills = _list('fills');
    return [
      for (final style in _list('cellXfs'))
        _style(
          CellFormat.of(
            style.number('numFmtId') ?? 0,
            patterns[style.number('numFmtId')],
          ),
          fonts.elementAtOrNull(style.number('fontId') ?? 0),
          fills.elementAtOrNull(style.number('fillId') ?? 0),
          style.child('alignment')?.getAttribute('horizontal'),
        ),
    ];
  }

  List<XmlElement> _list(String name) => [
    ...?_root?.child(name)?.childElements,
  ];

  CellStyle _style(
    CellFormat format,
    XmlElement? font,
    XmlElement? fill,
    String? align,
  ) {
    bool has(String name) {
      final flag = font?.child(name);
      return flag != null &&
          !const {'0', 'false'}.contains(flag.getAttribute('val'));
    }

    final pattern = fill?.child('patternFill');
    return CellStyle(
      format: format,
      isBold: has('b'),
      isItalic: has('i'),
      color: _color(font?.child('color')),
      fill: pattern?.getAttribute('patternType') == 'solid'
          ? _color(pattern?.child('fgColor'))
          : null,
      align: switch (align) {
        'left' => TextAlign.left,
        'center' || 'centerContinuous' => TextAlign.center,
        'right' => TextAlign.right,
        _ => null,
      },
    );
  }

  Color? _color(XmlElement? element) {
    if (element == null) return null;
    final hex = element.getAttribute('rgb');
    final theme = element.number('theme');
    final color = hex != null && hex.length >= 6
        ? parseHexColor(hex.substring(hex.length - 6))
        : theme == null
        ? null
        : _theme.elementAtOrNull(theme);
    final tint = double.tryParse(element.getAttribute('tint') ?? '') ?? 0;
    if (color == null || tint == 0) return color;
    final hsl = HSLColor.fromColor(color);
    final lightness = tint < 0
        ? hsl.lightness * (1 + tint)
        : hsl.lightness + (1 - hsl.lightness) * tint;
    return hsl.withLightness(lightness.clamp(0, 1)).toColor();
  }
}
