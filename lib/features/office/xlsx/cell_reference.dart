/// The place of a cell; rows and columns count from 0.
typedef CellPlace = ({int sheet, int row, int column});

String columnName(int column) {
  var rest = column + 1;
  var name = '';
  while (rest > 0) {
    final letter = (rest - 1) % 26;
    name = String.fromCharCode(0x41 + letter) + name;
    rest = (rest - 1) ~/ 26;
  }
  return name;
}

String cellName(int row, int column) => '${columnName(column)}${row + 1}';

final _cellName = RegExp(r'^\$?([A-Za-z]{1,3})\$?(\d{1,7})$');

({int row, int column})? parseCellName(String name) {
  final match = _cellName.firstMatch(name);
  if (match == null) return null;
  return (row: int.parse(match[2]!) - 1, column: columnNumber(match[1]!));
}

int columnNumber(String letters) =>
    letters.toUpperCase().codeUnits.fold(
      0,
      (number, letter) => number * 26 + letter - 0x40,
    ) -
    1;

final _movable = RegExp(
  '"[^"]*"' // A text in a formula.
  "|'[^']*'!" // The name of a sheet.
  r'|\[(?:[^\[\]]|\[[^\[\]]*\])*\]' // A column of a table, or another file.
  r'|[A-Za-z_][\w.]*(?=\()' // A function such as LOG10.
  r'|(?<![\w.])(\$?)([A-Z]{1,3}):(\$?)([A-Z]{1,3})(?![\w(!])' // Columns.
  r'|(?<![\w.$])(\$?)(\d{1,7}):(\$?)(\d{1,7})(?![\w(!.])' // Rows.
  r'|(?<![\w.])(\$?)([A-Z]{1,3})(\$?)(\d{1,7})(?![\w(!])',
);

/// The formula as it is after copying it [rows] down and [columns] right.
String moveFormula(String formula, int rows, int columns) {
  // What has a "$" before it stays.
  String column(String fixed, String letters) => fixed.isEmpty
      ? columnName(columnNumber(letters) + columns)
      : '$fixed$letters';
  String row(String fixed, String number) =>
      fixed.isEmpty ? '${int.parse(number) + rows}' : '$fixed$number';
  return formula.replaceAllMapped(_movable, (match) {
    if (match[2] case final first?) {
      return '${column(match[1]!, first)}:${column(match[3]!, match[4]!)}';
    }
    if (match[6] case final first?) {
      return '${row(match[5]!, first)}:${row(match[7]!, match[8]!)}';
    }
    if (match[10] case final letters?) {
      return '${column(match[9]!, letters)}${row(match[11]!, match[12]!)}';
    }
    return match[0]!;
  });
}
