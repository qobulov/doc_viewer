import 'cell_format.dart';
import 'cell_reference.dart';
import 'formula.dart';
import 'formula_index.dart';
import 'workbook.dart';

/// Shown for a formula that only Excel can calculate after a change.
class NotCalculated {
  const NotCalculated();

  @override
  String toString() => '…';
}

/// The values of a workbook after the user's changes. Formulas that do not
/// depend on a change keep the result that is stored in the file.
class Calculator implements CellSource {
  Calculator(this.workbook, this.inputs)
    : _changedIn = [for (final _ in workbook.sheets) <CellPlace>[]] {
    for (final place in inputs.keys) {
      _changedIn[place.sheet].add(place);
    }
  }

  final Workbook workbook;
  final Map<CellPlace, CellInput> inputs;
  final List<List<CellPlace>> _changedIn;
  final _values = <CellPlace, Object?>{};
  final _formulas = <CellPlace, Formula?>{};

  /// The cells of the file with a formula, and those where one was typed.
  late final _formulaCells = <CellPlace>{
    for (final (sheet, cells) in workbook.sheets.indexed)
      for (final MapEntry(:key, value: cell) in cells.cells.entries)
        if (cell.formula != null)
          (
            sheet: sheet,
            row: key ~/ Sheet.maxColumns,
            column: key % Sheet.maxColumns,
          ),
    for (final MapEntry(key: place, value: input) in inputs.entries)
      if (input.formula != null) place,
  };
  late final _affected = _findAffected();
  late final _affectedRows = FormulaRows(_affected, workbook.sheets.length);

  @override
  int? sheetNamed(String name) {
    final index = workbook.sheets.indexWhere(
      (sheet) => sheet.name.toLowerCase() == name.toLowerCase(),
    );
    return index < 0 ? null : index;
  }

  @override
  ({int rows, int columns}) sizeOf(int sheet) {
    final cells = workbook.sheets[sheet];
    var rows = cells.rowCount;
    var columns = cells.columnCount;
    for (final place in _changedIn[sheet]) {
      if (place.row >= rows) rows = place.row + 1;
      if (place.column >= columns) columns = place.column + 1;
    }
    return (rows: rows, columns: columns);
  }

  String? formulaAt(CellPlace place) {
    final input = inputs[place];
    return input != null ? input.formula : workbook.cell(place)?.formula;
  }

  /// Also a [NotCalculated] when the formula is not known to this app.
  Object? resultAt(CellPlace place) {
    try {
      return valueAt(place);
    } on UnknownFormulaException {
      return const NotCalculated();
    }
  }

  @override
  Object? valueAt(CellPlace place) {
    final input = inputs[place];
    if (input != null && input.formula == null) return input.value;
    if (!needsCalculation(place)) return workbook.cell(place)?.value;
    if (!_values.containsKey(place)) _calculateFrom(place);
    final value = _values[place];
    return value is NotCalculated ? throw UnknownFormulaException() : value;
  }

  /// Calculates [start] and before it all that it reads. Without recursion: a
  /// running balance is a chain of many thousand formulas.
  void _calculateFrom(CellPlace start) {
    final stack = [(place: start, before: _readBy(start).iterator)];
    final open = {start};
    final circular = <CellPlace>{};
    while (stack.isNotEmpty) {
      final (:place, :before) = stack.last;
      if (before.moveNext()) {
        final next = before.current;
        if (_values.containsKey(next)) continue;
        if (open.add(next)) {
          stack.add((place: next, before: _readBy(next).iterator));
        } else {
          circular.add(place); // A formula that depends on itself.
        }
        continue;
      }
      stack.removeLast();
      open.remove(place);
      _values[place] = circular.contains(place)
          ? const NotCalculated()
          : _calculate(place);
    }
  }

  /// The formulas that must be calculated before the one at [place].
  Iterable<CellPlace> _readBy(CellPlace place) sync* {
    for (final area in _formulaOf(place)?.areas ?? const <AreaReference>[]) {
      yield* _affectedRows.inside(area);
    }
  }

  Object? _calculate(CellPlace place) {
    final formula = _formulaOf(place);
    try {
      if (formula != null && _agreesWithExcel(place, formula)) {
        return formula.calculate(this);
      }
    } on UnknownFormulaException {
      // Only Excel can.
    }
    return const NotCalculated();
  }

  /// Whether this app gets the stored result from the stored values. If not,
  /// it would also calculate the new one in another way.
  bool _agreesWithExcel(CellPlace place, Formula formula) {
    final stored = inputs.containsKey(place)
        ? null
        : workbook.cell(place)?.value;
    if (stored == null) return true;
    final result = formula.calculate(_Stored(this));
    if (stored is num && result is num) {
      return (stored - result).abs() <= 1e-9 * (1 + stored.abs());
    }
    return stored == result;
  }

  Formula? _formulaOf(CellPlace place) => _formulas.putIfAbsent(place, () {
    final text = formulaAt(place);
    if (text == null) return null;
    try {
      return Formula.parse(text, place.sheet, this);
    } on FormatException {
      return null;
    }
  });

  /// Whether the stored result of a formula is missing or no longer right.
  bool needsCalculation(CellPlace place) => _affected.contains(place);

  /// The typed formulas, those without a result and those that cannot be read,
  /// which may depend on anything; then all that read one of these or a
  /// changed cell.
  Set<CellPlace> _findAffected() {
    final affected = <CellPlace>{};
    final readers = FormulaReaders();
    for (final place in _formulaCells) {
      final input = inputs[place];
      if (input != null && input.formula == null) continue;
      if (input != null || workbook.cell(place)?.value == null) {
        affected.add(place);
      } else if (inputs.isNotEmpty) {
        final formula = _formulaOf(place);
        if (formula == null || formula.hasNames) {
          affected.add(place);
        } else {
          for (final area in formula.areas) {
            readers.add(place, area);
          }
        }
      }
    }
    if (inputs.isEmpty) return affected;
    final changed = [...inputs.keys, ...affected];
    for (var i = 0; i < changed.length; i++) {
      readers.take(changed[i], (reader) {
        if (affected.add(reader)) changed.add(reader);
      });
    }
    return affected;
  }

  /// All formulas whose stored result has to be replaced.
  Iterable<CellPlace> get outdated => _formulaCells.where(
    (place) => !inputs.containsKey(place) && needsCalculation(place),
  );
}

/// The values as they are in the file.
class _Stored implements CellSource {
  const _Stored(this._calculator);

  final Calculator _calculator;

  @override
  int? sheetNamed(String name) => _calculator.sheetNamed(name);

  @override
  ({int rows, int columns}) sizeOf(int sheet) => _calculator.sizeOf(sheet);

  @override
  Object? valueAt(CellPlace place) => _calculator.workbook.cell(place)?.value;
}
