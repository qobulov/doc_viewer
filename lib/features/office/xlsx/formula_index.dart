import 'cell_reference.dart';
import 'formula.dart';
import 'workbook.dart';

/// Which formulas read a cell, to follow a change to all that depend on it.
class FormulaReaders {
  final _ofCell = <CellPlace, List<CellPlace>>{};

  /// Areas of a few columns by each of them; wider ones are looked at always.
  final _ofColumn = <(int, int), List<(CellRange, CellPlace)>>{};
  final _wide = <(AreaReference, CellPlace)>[];

  void add(CellPlace reader, AreaReference area) {
    final (:sheet, :range) = area;
    if (range.top == range.bottom && range.left == range.right) {
      final place = (sheet: sheet, row: range.top, column: range.left);
      (_ofCell[place] ??= []).add(reader);
    } else if (range.right - range.left < 32) {
      for (var column = range.left; column <= range.right; column++) {
        (_ofColumn[(sheet, column)] ??= []).add((range, reader));
      }
    } else {
      _wide.add((area, reader));
    }
  }

  /// Gives [reach] the formulas that read [place]. An area is given only once:
  /// its formula has to be calculated from then on.
  void take(CellPlace place, void Function(CellPlace reader) reach) {
    _ofCell.remove(place)?.forEach(reach);
    bool isRead(CellRange range, CellPlace reader) {
      final isInside =
          place.row >= range.top &&
          place.row <= range.bottom &&
          place.column >= range.left &&
          place.column <= range.right;
      if (isInside) reach(reader);
      return isInside;
    }

    _ofColumn[(place.sheet, place.column)]?.removeWhere(
      (entry) => isRead(entry.$1, entry.$2),
    );
    _wide.removeWhere(
      (entry) =>
          entry.$1.sheet == place.sheet && isRead(entry.$1.range, entry.$2),
    );
  }
}

/// Formula cells by their column, to find those inside an area quickly.
class FormulaRows {
  FormulaRows(Iterable<CellPlace> places, int sheets)
    : _columns = [for (var i = 0; i < sheets; i++) <int, List<int>>{}] {
    for (final place in places) {
      (_columns[place.sheet][place.column] ??= []).add(place.row);
    }
    for (final columns in _columns) {
      for (final rows in columns.values) {
        rows.sort();
      }
    }
  }

  final List<Map<int, List<int>>> _columns;

  Iterable<CellPlace> inside(AreaReference area) sync* {
    final (:sheet, :range) = area;
    for (final MapEntry(key: column, value: rows) in _columns[sheet].entries) {
      if (column < range.left || column > range.right) continue;
      for (var i = _firstFrom(rows, range.top); i < rows.length; i++) {
        if (rows[i] > range.bottom) break;
        yield (sheet: sheet, row: rows[i], column: column);
      }
    }
  }

  static int _firstFrom(List<int> sorted, int least) {
    var low = 0, high = sorted.length;
    while (low < high) {
      final middle = (low + high) ~/ 2;
      sorted[middle] < least ? low = middle + 1 : high = middle;
    }
    return low;
  }
}
