import 'package:xml/xml.dart';

import '../office_package.dart';
import 'cell_edits.dart';
import 'cell_format.dart';
import 'cell_reference.dart';
import 'workbook.dart';
import 'xlsx_reader.dart';

class _Table {
  _Table(this.sheet, this.part, this.root, this.range);

  final int sheet;
  final String part;
  final XmlElement root;
  final CellRange range;

  /// The new names by the old ones, both as formulas write them.
  final renamed = <String, String>{};

  String get name => root.getAttribute('displayName')?.toLowerCase() ?? '';

  bool holds(int onSheet, int row, int column) =>
      onSheet == sheet &&
      row >= range.top &&
      row <= range.bottom &&
      column >= range.left &&
      column <= range.right;
}

/// A table of Excel keeps the names of its columns a second time, apart from
/// the header cells. Excel calls the file damaged when the two differ.
class TableHeaders {
  TableHeaders(this._package, Workbook workbook)
    : _sheets = workbook.sheets,
      _tables = [
        for (final (index, sheet) in workbook.sheets.indexed)
          for (final part in _package.allRelated(sheet.part, 'table'))
            if (_package.xml(part)?.rootElement case final root?)
              if (parseRange(root.getAttribute('ref') ?? '') case final range?)
                _Table(index, part, root, range),
      ];

  final OfficePackage _package;
  final List<Sheet> _sheets;
  final List<_Table> _tables;

  /// The [inputs] with what was typed into a header as the text it has to be,
  /// and renames the columns. [texts] are the texts as typed.
  Map<CellPlace, CellInput> name(
    Map<CellPlace, CellInput> inputs,
    Map<String, String> texts,
  ) {
    final result = {...inputs};
    for (final place in inputs.keys) {
      for (final table in _tables) {
        if (place.row != table.range.top ||
            !table.holds(place.sheet, place.row, place.column) ||
            table.root.getAttribute('headerRowCount') == '0') {
          continue;
        }
        final text = xmlText(texts[cellId(place)]!);
        result[place] = CellInput(
          value: _rename(table, place.column - table.range.left, text),
        );
      }
    }
    return result;
  }

  /// Returns the name the column gets: never empty and never that of another.
  String _rename(_Table table, int index, String typed) {
    final columns = [
      ...?table.root.child('tableColumns')?.childrenNamed('tableColumn'),
    ];
    if (index >= columns.length) return typed;
    final taken = {
      for (final (other, column) in columns.indexed)
        if (other != index) column.getAttribute('name')?.toLowerCase(),
    };
    final wanted = typed.trim().isEmpty ? 'Column${index + 1}' : typed;
    var name = wanted;
    for (var i = 2; taken.contains(_stored(name).toLowerCase()); i++) {
      name = '$wanted$i';
    }
    final old = columns[index].getAttribute('name') ?? '';
    table.renamed[_quoted(old).toLowerCase()] = _quoted(_stored(name));
    _package.change(table.part);
    columns[index].setAttribute('name', _stored(name));
    return name;
  }

  /// A new line in a name is written as Excel writes it.
  static String _stored(String name) => name.replaceAllMapped(
    RegExp(r'[\t\n]'),
    (match) => match[0] == '\n' ? '_x000a_' : '_x0009_',
  );

  static String _quoted(String name) =>
      name.replaceAllMapped(RegExp(r"[\[\]#']"), (match) => "'${match[0]}");

  /// Formulas such as "Table1[Price]" follow the new names. Call it after the
  /// cells are written.
  void renameInFormulas() {
    if (_tables.every((table) => table.renamed.isEmpty)) return;
    for (final (index, sheet) in _sheets.indexed) {
      final root = _package.xml(sheet.part)!.rootElement;
      for (final (:row, :column, :cell) in cellElements(root)) {
        final own = _tables
            .where((table) => table.holds(index, row, column))
            .firstOrNull;
        _update(sheet.part, cell.child('f'), own);
      }
    }
    for (final table in _tables) {
      for (final element in table.root.descendantElements) {
        if (element.name.local.endsWith('Formula')) {
          _update(table.part, element, table);
        }
      }
    }
    final main = workbookPart(_package);
    final names = _package.xml(main)!.rootElement.child('definedNames');
    for (final element in names?.childElements ?? const <XmlElement>[]) {
      _update(main, element, null);
    }
  }

  /// A text, a sheet, or a reference to a table with its name before it.
  static final _reference = RegExp(
    r'''"[^"]*"|'[^']*'!|([\p{L}_\\][\p{L}\d_.\\]*)?'''
    r'''(\[(?:'.|[^\[\]']|\[(?:'.|[^\[\]'])*\])*\])''',
    unicode: true,
  );

  static final _column = RegExp(r"\[(@?)((?:'.|[^\[\]'])*)\]");

  /// [own] is the table around the formula, which it need not name.
  void _update(String part, XmlElement? formula, _Table? own) {
    if (formula == null) return;
    final before = formula.innerText;
    final after = before.replaceAllMapped(_reference, (match) {
      final brackets = match[2];
      if (brackets == null) return match[0]!;
      final name = match[1]?.toLowerCase() ?? own?.name;
      final table = _tables.where((table) => table.name == name).firstOrNull;
      if (table == null) return match[0]!;
      final columns = brackets.replaceAllMapped(_column, (column) {
        final renamed = table.renamed[column[2]!.toLowerCase()];
        return renamed == null ? column[0]! : '[${column[1]}$renamed]';
      });
      return '${match[1] ?? ''}$columns';
    });
    if (after == before) return;
    _package.change(part);
    formula.innerText = after;
  }
}
