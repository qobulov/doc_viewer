import 'dart:isolate';

import 'package:xml/xml.dart';

import '../office_package.dart';
import 'calculator.dart';
import 'cell_edits.dart';
import 'cell_reference.dart';
import 'table_headers.dart';
import 'workbook.dart';
import 'xlsx_reader.dart';

/// Writes [source] with some cells changed. Formulas that depend on them get
/// their new result, or none when only Excel can calculate it.
Future<void> writeXlsx({
  required String source,
  required String target,
  required Map<String, String> texts,
}) => Isolate.run(() async {
  final package = await OfficePackage.open(source);
  final workbook = readWorkbook(package);
  final headers = TableHeaders(package, workbook);
  final inputs = headers.name(inputsOf(workbook, texts), texts);
  final calculator = Calculator(workbook, inputs);
  final outdated = [...calculator.outdated];
  for (final (index, sheet) in workbook.sheets.indexed) {
    final changed = [...inputs.keys.where((place) => place.sheet == index)];
    final results = [...outdated.where((place) => place.sheet == index)];
    if (changed.isEmpty && results.isEmpty) continue;
    _SheetWriter(package.change(sheet.part).rootElement, sheet)
      ..change(changed, calculator)
      ..updateResults(results, calculator);
  }
  headers.renameInFormulas();
  _letExcelCalculate(package);
  await package.save(target);
});

/// Makes Excel calculate everything again when it opens the file.
void _letExcelCalculate(OfficePackage package) {
  final main = workbookPart(package);
  final root = package.change(main).rootElement;
  var settings = root.child('calcPr');
  if (settings == null) {
    settings = _elementLike(root, 'calcPr');
    const before = {
      'sheets',
      'functionGroups',
      'externalReferences',
      'definedNames',
    };
    final last = root.childElements.lastWhere(
      (element) => before.contains(element.name.local),
    );
    root.children.insert(root.children.indexOf(last) + 1, settings);
  }
  settings.setAttribute('fullCalcOnLoad', '1');
  _removeCalculationOrder(package, main);
}

/// The list of formula cells would be wrong now; Excel makes a new one.
void _removeCalculationOrder(OfficePackage package, String main) {
  final part = package.related(main, 'calcChain');
  if (part == null) return;
  package.remove(part);
  _removeWhere(
    package.change('[Content_Types].xml').rootElement,
    (element) => element.getAttribute('PartName') == '/$part',
  );
  _removeWhere(
    package.change(OfficePackage.relationsPart(main)).rootElement,
    (element) => element.getAttribute('Type')?.endsWith('/calcChain') ?? false,
  );
}

void _removeWhere(XmlElement parent, bool Function(XmlElement) test) {
  for (final element in [...parent.childElements.where(test)]) {
    element.remove();
  }
}

/// A new element with the same prefix as [other].
XmlElement _elementLike(XmlElement other, String name) =>
    XmlElement(XmlName.parts(name, prefix: other.name.prefix));

class _SheetWriter {
  _SheetWriter(this._root, this._sheet) {
    for (final (:row, :column, :cell) in cellElements(_root)) {
      _elements[Sheet.key(row, column)] = cell;
    }
  }

  final XmlElement _root;
  final Sheet _sheet;
  final _elements = <int, XmlElement>{};
  Map<int, XmlElement>? _rows;

  void change(List<CellPlace> places, Calculator calculator) {
    for (final place in places) {
      final key = Sheet.key(place.row, place.column);
      final formula = calculator.formulaAt(place);
      final value = calculator.resultAt(place);
      final known = _elements[key];
      if (known == null && formula == null && value == null) continue;
      final cell = known ?? _newCell(place);
      _releaseShared(cell);
      _removeWhere(
        cell,
        (child) => const {'f', 'v', 'is'}.contains(child.name.local),
      );
      if (formula != null) {
        final element = _elementLike(cell, 'f')..innerText = formula;
        cell.children.insert(0, element);
      }
      _setValue(cell, value, isResult: formula != null);
    }
  }

  void updateResults(List<CellPlace> places, Calculator calculator) {
    for (final place in places) {
      final cell = _elements[Sheet.key(place.row, place.column)];
      if (cell == null) continue;
      cell.child('v')?.remove();
      _setValue(cell, calculator.resultAt(place), isResult: true);
    }
  }

  void _setValue(XmlElement cell, Object? value, {required bool isResult}) {
    cell.removeAttribute('t');
    if (value == null || value is NotCalculated) return;
    final type = switch (value) {
      String() => isResult ? 'str' : 'inlineStr',
      bool() => 'b',
      CellError() => 'e',
      _ => null,
    };
    if (type != null) cell.setAttribute('t', type);
    final XmlElement element;
    if (type == 'inlineStr') {
      final text = _elementLike(cell, 't')
        ..innerText = '$value'
        ..setAttribute('xml:space', 'preserve');
      element = _elementLike(cell, 'is')..children.add(text);
    } else {
      element = _elementLike(cell, 'v')
        ..innerText = value is bool ? (value ? '1' : '0') : '$value';
    }
    final formula = cell.child('f');
    cell.children.insert(
      formula == null ? 0 : cell.children.indexOf(formula) + 1,
      element,
    );
  }

  /// Cells with a shared formula refer to the first of them. When one is
  /// changed, the others get a formula of their own.
  void _releaseShared(XmlElement cell) {
    final formula = cell.child('f');
    if (formula?.getAttribute('t') != 'shared') return;
    final id = formula!.getAttribute('si');
    for (final MapEntry(:key, value: other) in _elements.entries) {
      final shared = other.child('f');
      if (shared == null || shared.getAttribute('t') != 'shared') continue;
      if (shared.getAttribute('si') != id) continue;
      shared.innerText = _sheet.cells[key]?.formula ?? '';
      for (final name in const ['t', 'si', 'ref']) {
        shared.removeAttribute(name);
      }
    }
  }

  XmlElement _newCell(CellPlace place) {
    final row = _row(place.row);
    // It says how many columns the row has.
    row.removeAttribute('spans');
    _root.child('dimension')?.remove();
    final cell = _elementLike(row, 'c')
      ..setAttribute('r', cellName(place.row, place.column));
    final style = _sheet.newStyle(place.row, place.column);
    if (style != 0) cell.setAttribute('s', '$style');
    XmlElement? next;
    for (final other in row.childrenNamed('c')) {
      final column = parseCellName(other.getAttribute('r') ?? '')?.column;
      if (column != null && column > place.column) {
        next = other;
        break;
      }
    }
    row.children.insert(
      next == null ? row.children.length : row.children.indexOf(next),
      cell,
    );
    return _elements[Sheet.key(place.row, place.column)] = cell;
  }

  XmlElement _row(int row) {
    final data = _root.child('sheetData')!;
    final rows = _rows ??= _readRows(data);
    final known = rows[row];
    if (known != null) return known;
    final element = _elementLike(data, 'row')..setAttribute('r', '${row + 1}');
    XmlElement? next;
    for (final MapEntry(:key, :value) in rows.entries) {
      if (key > row && (next == null || key < next.number('r')! - 1)) {
        next = value;
      }
    }
    data.children.insert(
      next == null ? data.children.length : data.children.indexOf(next),
      element,
    );
    return rows[row] = element;
  }

  /// Writes the names of rows and cells that are left out, so that new ones
  /// can be put between them.
  Map<int, XmlElement> _readRows(XmlElement data) {
    for (final (:row, :column, :cell) in [...cellElements(_root)]) {
      cell.setAttribute('r', cellName(row, column));
    }
    final rows = <int, XmlElement>{};
    var number = -1;
    for (final element in data.childrenNamed('row')) {
      number = (element.number('r') ?? number + 2) - 1;
      element.setAttribute('r', '${number + 1}');
      rows[number] = element;
    }
    return rows;
  }
}
