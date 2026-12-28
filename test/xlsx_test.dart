import 'dart:io';

import 'package:doc_viewer/features/office/xlsx/calculator.dart';
import 'package:doc_viewer/features/office/xlsx/cell_edits.dart';
import 'package:doc_viewer/features/office/xlsx/cell_format.dart';
import 'package:doc_viewer/features/office/xlsx/cell_reference.dart';
import 'package:doc_viewer/features/office/xlsx/workbook.dart';
import 'package:doc_viewer/features/office/xlsx/xlsx_reader.dart';
import 'package:doc_viewer/features/office/xlsx/xlsx_writer.dart';
import 'package:flutter_test/flutter_test.dart';

const path = 'test/office/namuna.xlsx';

CellPlace at(String name, [int sheet = 0]) {
  final (:row, :column) = parseCellName(name)!;
  return (sheet: sheet, row: row, column: column);
}

String id(String name, [int sheet = 0]) => cellId(at(name, sheet));

/// The result of a formula in a sheet with these cells.
Object? calculate(String formula, [Map<String, Object?> cells = const {}]) {
  final sheet = Sheet(
    name: 'S 1',
    part: '',
    cells: {
      for (final MapEntry(:key, :value) in cells.entries)
        Sheet.key(at(key).row, at(key).column): Cell(value: value),
    },
    rowCount: 20,
    columnCount: 10,
    columnWidths: const {},
    merged: const [],
  );
  return Calculator(Workbook([sheet], const [], startsIn1904: false), {
    at('J20'): CellInput(formula: formula),
  }).resultAt(at('J20'));
}

void main() {
  test('names of cells', () {
    expect([0, 25, 26, 701, 702].map(columnName), [
      'A',
      'Z',
      'AA',
      'ZZ',
      'AAA',
    ]);
    expect(columnNumber('AAA'), 702);
    expect(
      moveFormula(r'A1+$B$2+LOG10(C3)&"D4"+Sheet1!E5+DATA1', 2, 1),
      r'B3+$B$2+LOG10(D5)&"D4"+Sheet1!F7+DATA1',
    );
  });

  test('formulas', () {
    const cells = {'A1': 2, 'A2': 3.5, 'A3': 'matn', 'B1': true, 'C1': 0};
    final expected = <String, Object?>{
      '1+2*3^2': 19,
      '-2^2': 4,
      '10-4-3': 3,
      '50%*A1': 1,
      'SUM(A1:A3)': 5.5,
      'SUM(A:A)': 5.5,
      'AVERAGE(A1;A2)': 2.75,
      'COUNT(A1:A9)': 2,
      'COUNTA(A1:A9)': 3,
      'MAX(A1:A3)-MIN(A1:A3)': 1.5,
      'ROUND(2.345,2)': 2.35,
      'ROUND(-1250,-2)': -1300,
      'IF(A1>1,"ha","yo\'\'q")': 'ha',
      'IF(A3="MATN",1,0)': 1,
      'A3&" "&A1': 'matn 2',
      "'S 1'!A1*2": 4,
      'A1/C1': CellError.divisionByZero,
      'IFERROR(A1/C1,"-")': '-',
      'A3+1': CellError.value,
      'AND(A1>1,B1)': true,
      'D9': 0,
    };
    for (final MapEntry(key: formula, :value) in expected.entries) {
      expect(calculate(formula, cells), value, reason: formula);
    }
    for (final unknown in ['VLOOKUP(1,A1:B2,2)', 'nomi+1', '1+', 'J20+1']) {
      expect(calculate(unknown, cells), isA<NotCalculated>(), reason: unknown);
    }
  });

  test('number formats', () {
    String show(num value, String pattern) =>
        CellFormat.of(200, pattern).show(value);
    expect(show(1234567.891, '#,##0.00'), '1\u00A0234\u00A0567.89');
    expect(show(0.125, '0.0%'), '12.5%');
    expect(show(46384, 'dd/mm/yyyy'), '28.12.2026');
    expect(show(46384.5, 'dd.mm.yyyy hh:mm'), '28.12.2026 12:00');
    expect(show(0.75, 'h:mm'), '18:00');
    expect(show(5, r'#,##0 "so‘m"'), '5so‘m');
    expect(const CellFormat().show(0.1 + 0.2), '0.3');
  });

  test('what the user types', () {
    Object? typed(String text, {Object? old, String pattern = ''}) =>
        CellInput.parse(
          text,
          Cell(value: old),
          CellFormat.of(200, pattern),
          from1904: false,
        ).value;
    expect(typed('12,5'), 12.5);
    expect(typed('1 200 000'), 1200000);
    expect(typed('007'), '007');
    expect(typed('8600123412341234'), '8600123412341234');
    expect(typed('998901112233', old: '998901234567'), '998901112233');
    expect(typed('15%'), 0.15);
    expect(typed('28.12.2026', pattern: 'dd.mm.yyyy'), 46384);
    expect(typed('31.02.2026', pattern: 'dd.mm.yyyy'), '31.02.2026');
    expect(typed('  '), isNull);
    expect(
      CellInput.parse(
        '=A1*2',
        null,
        const CellFormat(),
        from1904: false,
      ).formula,
      'A1*2',
    );
  });

  test('change cells: results follow, also on other sheets', () async {
    final folder = Directory.systemTemp.createTempSync('xlsx');
    addTearDown(() => folder.deleteSync(recursive: true));
    final before = await readXlsx(path);
    expect(before.sheets.map((sheet) => sheet.name), ['Savdo', 'Hisobot']);
    expect(before.cell(at('E2'))?.value, 21600000);
    expect(before.sheets.first.merged, hasLength(1));
    expect(before.styleOf(before.cell(at('A1'))).isBold, isTrue);

    final target = '${folder.path}/copy.xlsx';
    await writeXlsx(
      source: path,
      target: target,
      texts: {
        id('C2'): '3',
        id('B3'): 'Klaviatura & <sichqoncha>',
        id('A4'): '25.12.2026',
        id('F4'): '50%',
        id('C8'): '008',
        id('H12'): '=C2+1',
        id('B7'): '',
        // Typed back to what it was.
        id('D4'): editText(before, before.cell(at('D4'))),
      },
    );
    final after = await readXlsx(target);
    Object? value(String name, [int sheet = 0]) =>
        after.cell(at(name, sheet))?.value;
    expect(value('C2'), 3);
    expect(value('E2'), closeTo(32400000, 1e-6));
    expect(value('B3'), 'Klaviatura & <sichqoncha>');
    expect(value('A4'), parseDate('25.12.2026', from1904: false));
    expect(value('E4'), closeTo(3750000.75, 1e-6));
    expect(value('C5'), 11);
    expect(value('E5'), closeTo(32400000 + 712500 + 3750000.75, 1e-6));
    expect(value('C8'), '008');
    expect(value('H12'), 4);
    expect(after.cell(at('H12'))?.formula, 'C2+1');
    expect(value('B7'), isNull);
    expect(value('D4'), 2500000.5);
    expect(value('B1', 1), closeTo(2 * (value('E5')! as num), 1e-6));
    // VLOOKUP is left to Excel, with its formula.
    expect(value('B3', 1), isNull);
    expect(after.cell(at('B3', 1))?.formula, contains('VLOOKUP'));
    expect(after.cell(at('E2'))?.style, before.cell(at('E2'))?.style);
  });
}
