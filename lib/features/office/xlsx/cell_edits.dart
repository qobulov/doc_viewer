import 'cell_format.dart';
import 'cell_reference.dart';
import 'workbook.dart';

/// Edits are kept by the id of a cell, such as "0!4:2".
String cellId(CellPlace place) => '${place.sheet}!${place.row}:${place.column}';

CellPlace placeOf(String id) {
  final [sheet, row, column] = id.split(RegExp('[!:]'));
  return (
    sheet: int.parse(sheet),
    row: int.parse(row),
    column: int.parse(column),
  );
}

/// What the user typed, understood with the format of each cell.
Map<CellPlace, CellInput> inputsOf(
  Workbook workbook,
  Map<String, String> texts,
) {
  final inputs = <CellPlace, CellInput>{};
  for (final MapEntry(key: id, value: text) in texts.entries) {
    final place = placeOf(id);
    final cell = workbook.cellOrNew(place);
    // Undone by hand: the cell keeps what it had, also hidden decimals.
    if (text == editText(workbook, cell)) continue;
    inputs[place] = CellInput.parse(
      text,
      cell,
      workbook.styleOf(cell).format,
      from1904: workbook.startsIn1904,
    );
  }
  return inputs;
}

/// The content of a cell as the user types it.
String editText(Workbook workbook, Cell? cell) {
  if (cell == null) return '';
  if (cell.formula case final formula?) return '=$formula';
  final format = workbook.styleOf(cell).format;
  return switch (cell.value) {
    final num number when format.kind == FormatKind.percent =>
      '${plainNumber(number * 100)}%',
    final num number
        when format.kind == FormatKind.date ||
            format.kind == FormatKind.duration =>
      format.show(number, from1904: workbook.startsIn1904),
    final num number => plainNumber(number),
    final value => const CellFormat().show(value),
  };
}
