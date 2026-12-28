import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:doc_viewer/features/office/docx_reader.dart';
import 'package:doc_viewer/features/office/docx_view.dart';
import 'package:doc_viewer/features/office/old/doc_reader.dart';
import 'package:doc_viewer/features/office/styled_text.dart';
import 'package:doc_viewer/features/office/xlsx/calculator.dart';
import 'package:doc_viewer/features/office/xlsx/cell_edits.dart';
import 'package:doc_viewer/features/office/xlsx/cell_format.dart';
import 'package:doc_viewer/features/office/xlsx/cell_reference.dart';
import 'package:doc_viewer/features/office/xlsx/workbook.dart';
import 'package:doc_viewer/features/office/xlsx/xlsx_reader.dart';
import 'package:doc_viewer/features/office/xlsx/xlsx_view.dart';
import 'package:doc_viewer/features/office/xlsx/xlsx_writer.dart';
import 'package:doc_viewer/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:two_dimensional_scrollables/two_dimensional_scrollables.dart';

/// Cases found by reading the code; each builds the smallest file for itself.
CellPlace at(String name) {
  final (:row, :column) = parseCellName(name)!;
  return (sheet: 0, row: row, column: column);
}

String id(String name) => cellId(at(name));

Workbook book(Map<String, Cell> cells, {List<CellStyle> styles = const []}) =>
    Workbook(
      [
        Sheet(
          name: 'S',
          part: '',
          cells: {
            for (final MapEntry(:key, :value) in cells.entries)
              Sheet.key(at(key).row, at(key).column): value,
          },
          rowCount: 50,
          columnCount: 10,
          columnWidths: const {},
          merged: const [],
        ),
      ],
      styles,
      startsIn1904: false,
    );

Object? calculate(String formula, [Map<String, Object?> cells = const {}]) =>
    Calculator(
      book({
        for (final MapEntry(:key, :value) in cells.entries)
          key: Cell(value: value),
      }),
      {at('J20'): CellInput(formula: formula)},
    ).resultAt(at('J20'));

const _sheetNames = 'http://schemas.openxmlformats.org';

String inline(String name, String text) =>
    '<c r="$name" t="inlineStr"><is><t>$text</t></is></c>';

/// A workbook with one sheet; [table] is the XML of a table of that sheet.
Future<String> makeXlsx(
  Directory folder, {
  required String rows,
  String before = '',
  String styles = '',
  String? table,
}) async {
  const main = '$_sheetNames/spreadsheetml/2006/main';
  const links = '$_sheetNames/package/2006/relationships';
  const kinds = '$_sheetNames/officeDocument/2006/relationships';
  String relations(String type, String target) =>
      '<Relationships xmlns="$links">'
      '<Relationship Id="r1" Type="$kinds/$type" Target="$target"/>'
      '</Relationships>';
  final parts = {
    '[Content_Types].xml':
        '<Types xmlns="$_sheetNames/package/2006/content-types">'
        '<Default Extension="rels" ContentType='
        '"application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/xl/workbook.xml" ContentType="application/'
        'vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
        '<Override PartName="/xl/worksheets/sheet1.xml" ContentType='
        '"application/vnd.openxmlformats-officedocument.spreadsheetml.'
        'worksheet+xml"/></Types>',
    '_rels/.rels': relations('officeDocument', 'xl/workbook.xml'),
    'xl/workbook.xml':
        '<workbook xmlns="$main" xmlns:r="$kinds"><sheets>'
        '<sheet name="S" sheetId="1" r:id="r1"/></sheets></workbook>',
    'xl/_rels/workbook.xml.rels':
        '<Relationships xmlns="$links">'
        '<Relationship Id="r1" Type="$kinds/worksheet" '
        'Target="worksheets/sheet1.xml"/>'
        '<Relationship Id="r2" Type="$kinds/styles" Target="styles.xml"/>'
        '</Relationships>',
    'xl/styles.xml': '<styleSheet xmlns="$main">$styles</styleSheet>',
    'xl/worksheets/sheet1.xml':
        '<worksheet xmlns="$main">$before<sheetData>$rows</sheetData>'
        '</worksheet>',
    if (table != null) ...{
      'xl/worksheets/_rels/sheet1.xml.rels': relations(
        'table',
        '../tables/table1.xml',
      ),
      'xl/tables/table1.xml': table,
    },
  };
  final archive = Archive();
  for (final MapEntry(:key, :value) in parts.entries) {
    archive.add(ArchiveFile.string(key, value));
  }
  final path = '${folder.path}/made.xlsx';
  await File(path).writeAsBytes(ZipEncoder().encodeBytes(archive));
  return path;
}

String part(String path, String name) => utf8.decode(
  ZipDecoder().decodeBytes(File(path).readAsBytesSync()).find(name)!.content,
);

void main() {
  late Directory folder;

  setUp(() => folder = Directory.systemTemp.createTempSync('audit'));
  tearDown(() => folder.deleteSync(recursive: true));

  Future<String> write(String source, Map<String, String> texts) async {
    final target = '${folder.path}/copy.xlsx';
    await writeXlsx(source: source, target: target, texts: texts);
    return target;
  }

  group('typed formulas', () {
    CellInput typed(String text) =>
        CellInput.parse(text, null, const CellFormat(), from1904: false);

    test('";" between arguments is written as ","', () {
      expect(typed('=SUM(A1;A2)').formula, 'SUM(A1,A2)');
      expect(typed('=IF(A1="a;b";1;2)').formula, 'IF(A1="a;b",1,2)');
      expect(typed("='a;b'!A1").formula, "'a;b'!A1");
      expect(typed('=SUM(1:5)').formula, 'SUM(1:5)');
    });

    test('what is no formula stays a text', () {
      for (final text in ['=A1*1,5', '=A1+', '===', '= ', '="ab']) {
        expect(typed(text).formula, isNull, reason: text);
        expect(typed(text).value, text, reason: text);
      }
    });

    test('pasted control characters are left out', () async {
      final source = await makeXlsx(
        folder,
        rows: '<row r="1">${inline('A1', 'x')}</row>',
      );
      final copy = await write(source, {id('A1'): 'a\u000Bb\u0001c'});
      expect((await readXlsx(copy)).cell(at('A1'))?.value, 'abc');
      expect(part(copy, 'xl/worksheets/sheet1.xml'), isNot(contains('\u000B')));
    });
  });

  group('results', () {
    test('a single cell counts like an area', () {
      const cells = {'A1': 10, 'C1': 'x', 'D1': true};
      final expected = <String, Object?>{
        'AVERAGE(A1,B1)': 10,
        'MIN(A1,B1)': 10,
        'PRODUCT(A1,B1,C1)': 10,
        'SUM(A1,C1,D1)': 10,
        'SUM((A1),IF(1,C1))': 10,
        'COUNT(A1,B1,C1)': 1,
        'COUNTA(A1,B1,C1)': 2,
        'C1&"y"': 'xy',
        'B1': 0,
        'IFERROR(C1,1)': 'x',
        // Typed into the formula itself, a value is not left out.
        'SUM(A1,TRUE,"2")': 13,
      };
      for (final MapEntry(key: formula, :value) in expected.entries) {
        expect(calculate(formula, cells), value, reason: formula);
      }
    });

    test('too large or impossible numbers are #NUM!', () {
      const number = CellError('#NUM!');
      expect(calculate('(-8)^(1/3)'), number);
      expect(calculate('10^400'), number);
      expect(calculate('IFERROR(10^400,7)'), 7);
      expect(calculate('10^19'), 1e19);
      expect(calculate('999999999999*999999999999'), greaterThan(9.9e23));
      expect(calculate('2^3*2'), 16);
      final huge = CellInput.parse(
        '1e999',
        null,
        const CellFormat(),
        from1904: false,
      );
      expect(huge.value, '1e999');
    });

    Calculator running(
      int rows,
      CellPlace changed,
      String Function(int) of, [
      int Function(int)? stored,
    ]) => Calculator(
      Workbook(
        [
          Sheet(
            name: 'S',
            part: '',
            cells: {
              for (var row = 0; row < rows; row++) ...{
                Sheet.key(row, 0): const Cell(value: 1),
                Sheet.key(row, 1): Cell(
                  value: stored?.call(row) ?? row + 1,
                  formula: of(row),
                ),
              },
            },
            rowCount: rows,
            columnCount: 2,
            columnWidths: const {},
            merged: const [],
          ),
        ],
        const [],
        startsIn1904: false,
      ),
      {changed: const CellInput(value: 5)},
    );

    String chain(int row) => row == 0 ? 'A1' : 'B$row+A${row + 1}';

    test('a long chain of formulas, asked from its end', () {
      final calculator = running(100000, at('A1'), chain);
      expect(calculator.resultAt((sheet: 0, row: 99999, column: 1)), 100004);
    });

    test('a chain that refers downward', () {
      const last = 30000;
      final calculator = running(
        last,
        at('A$last'),
        (row) => row == last - 1 ? 'A$last' : 'B${row + 2}+A${row + 1}',
        (row) => last - row,
      );
      expect(calculator.outdated, hasLength(last));
      expect(calculator.resultAt(at('B1')), last + 4);
    });

    test('running totals do not slow down a change elsewhere', () {
      final calculator = running(
        20000,
        at('D1'),
        (row) => 'SUM(A1:A${row + 1})',
      );
      final watch = Stopwatch()..start();
      expect(calculator.outdated, isEmpty);
      expect(watch.elapsed, lessThan(const Duration(seconds: 3)));
    });

    test('formulas in a circle end', () {
      final calculator = Calculator(
        book(const {
          'A1': Cell(value: 1, formula: 'B1+C1'),
          'B1': Cell(value: 1, formula: 'A1'),
          'C1': Cell(value: 0),
          'D1': Cell(value: 1, formula: 'D1+C1'),
        }),
        {at('C1'): const CellInput(value: 1)},
      );
      for (final name in ['A1', 'B1', 'D1']) {
        expect(calculator.resultAt(at(name)), isA<NotCalculated>());
      }
    });
  });

  test('moved formulas: whole columns, rows and table columns', () {
    expect(moveFormula('SUM(B:B)+C1', 1, 1), 'SUM(C:C)+D2');
    expect(moveFormula(r'SUM($B:C)', 0, 2), r'SUM($B:E)');
    expect(moveFormula(r'SUM(2:3)+SUM($4:5)', 2, 1), r'SUM(4:5)+SUM($4:7)');
    expect(
      moveFormula('T[[#This Row],[Q1]]*[@AB2]+A1', 1, 0),
      'T[[#This Row],[Q1]]*[@AB2]+A2',
    );
    expect(moveFormula('[1]Sheet1!A1', 1, 0), '[1]Sheet1!A2');
  });

  group('what is typed', () {
    Object? typed(String text, String pattern) => CellInput.parse(
      text,
      null,
      CellFormat.of(200, pattern),
      from1904: false,
    ).value;

    test('a number in a percent cell is a percent, as in Excel', () {
      expect(typed('20', '0%'), 0.2);
      expect(typed('-20', '0.00%'), -0.2);
      expect(typed('1', '0%'), 0.01);
      expect(typed('0,2', '0%'), 0.2);
      expect(typed('20%', '0%'), 0.2);
      expect(typed('salom', '0%'), 'salom');
    });

    test('a time stays a time', () {
      expect(typed('19:00', 'h:mm'), 19 / 24);
      expect(typed('08:30:30', 'hh:mm:ss'), 30630 / 86400);
      expect(typed('36:00', '[h]:mm'), 1.5);
      expect(typed('19:75', 'h:mm'), '19:75');
      expect(typed('19:00', 'dd.mm.yyyy'), '19:00');
    });
  });

  test('elapsed time and scaled or fraction formats', () {
    String show(num value, String pattern) =>
        CellFormat.of(200, pattern).show(value);
    expect(show(1.5, '[h]:mm'), '36:00');
    expect(show(1.5, '[h]:mm:ss'), '36:00');
    expect(CellFormat.of(46, null).show(1.5), '36:00');
    expect(show(1 / 24 + 1 / 86400, '[mm]:ss'), '60:01');
    expect(show(-0.5, '[h]:mm'), '-12:00');
    expect(show(1500000, '#,##0,, "mln"'), '2mln');
    expect(show(1500000, '0.0,,"M"'), '1.5M');
    expect(show(1234567, '#,##0,'), '1\u00A0235');
    expect(show(1234567, '#,##0'), '1\u00A0234\u00A0567');
    expect(show(0.5, '# ?/?'), '0.5');
    expect(show(2.25, '# ??/16'), '2.25');
  });

  test('a new cell takes the format of its row or column', () async {
    final source = await makeXlsx(
      folder,
      styles:
          '<cellXfs><xf numFmtId="0"/><xf numFmtId="14"/>'
          '<xf numFmtId="9"/></cellXfs>',
      before: '<cols><col min="1" max="2" width="12" style="1"/></cols>',
      rows:
          '<row r="1">${inline('A1', 'sana')}</row>'
          '<row r="3" s="2" customFormat="1"></row>',
    );
    final copy = await write(source, {id('A2'): '28.12.2026', id('B3'): '20'});
    final after = await readXlsx(copy);
    expect(after.cell(at('A2'))?.value, 46384);
    expect(after.cell(at('A2'))?.style, 1);
    expect(after.cell(at('B3'))?.value, 0.2);
    expect(after.cell(at('B3'))?.style, 2);
  });

  group('the header of a table', () {
    const table =
        '<table xmlns="$_sheetNames/spreadsheetml/2006/main" id="1" '
        'name="T" displayName="T" ref="A1:C2"><tableColumns count="3">'
        '<tableColumn id="1" name="Nomi"/><tableColumn id="2" name="Soni"/>'
        '<tableColumn id="3" name="Jami"><calculatedColumnFormula>'
        'T[[#This Row],[Soni]]*2</calculatedColumnFormula></tableColumn>'
        '</tableColumns></table>';

    Future<String> source() => makeXlsx(
      folder,
      table: table,
      rows:
          '<row r="1">${inline('A1', 'Nomi')}${inline('B1', 'Soni')}'
          '${inline('C1', 'Jami')}</row>'
          '<row r="2">${inline('A2', 'un')}<c r="B2"><v>2</v></c>'
          '<c r="C2"><f>T[[#This Row],[Soni]]*2+U[Soni]</f><v>4</v></c></row>',
    );

    test('is renamed with its cell and in the formulas', () async {
      final copy = await write(await source(), {id('B1'): 'Miqdor <"&">'});
      final xml = part(copy, 'xl/tables/table1.xml');
      expect(xml, contains('name="Miqdor &lt;&quot;&amp;&quot;>"'));
      expect(xml, contains('T[[#This Row],[Miqdor &lt;"&amp;">]]*2'));
      final after = await readXlsx(copy);
      expect(after.cell(at('B1'))?.value, 'Miqdor <"&">');
      expect(
        after.cell(at('C2'))?.formula,
        contains('[Miqdor <"&">]]*2+U[Soni]'),
      );
    });

    test('is always a text of its own', () async {
      final copy = await write(await source(), {
        id('A1'): '2026',
        id('B1'): 'dona',
        id('C1'): '',
      });
      final after = await readXlsx(copy);
      expect(
        [
          for (final name in ['A1', 'B1', 'C1']) after.cell(at(name))?.value,
        ],
        ['2026', 'dona', 'Column3'],
      );
      final xml = part(copy, 'xl/tables/table1.xml');
      for (final name in ['2026', 'dona', 'Column3']) {
        expect(xml, contains('name="$name"'));
      }
    });

    test('does not get the name of another column', () async {
      final copy = await write(await source(), {id('B1'): 'NOMI'});
      expect((await readXlsx(copy)).cell(at('B1'))?.value, 'NOMI2');
    });

    test('other cells leave the table alone', () async {
      final copy = await write(await source(), {id('B2'): '3'});
      expect(part(copy, 'xl/tables/table1.xml'), table);
    });
  });

  test('a DOC name on an RTF file', () async {
    final file = File('${folder.path}/x.doc')
      ..writeAsStringSync(r'{\rtf1 salom\par}');
    final blocks = await readDoc(file.path);
    expect((blocks.single as DocParagraph).text.text, 'salom');
  });

  Widget app(Widget home) => MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: home),
  );

  testWidgets('a picture in a table cell makes its row as high as it is', (
    tester,
  ) async {
    final png = base64.decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk'
      '+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
    );
    DocParagraph text(
      String id,
      String text, [
      List<DocImage> images = const [],
    ]) => DocParagraph(
      StyledParagraph(id: id, pieces: [text], looks: const [RunLook()]),
      images,
      0,
    );
    DocRow row(List<DocBlock> blocks, {double width = 200}) => DocRow([
      DocCell(blocks, width, null),
      DocCell([text('b', 'b')], 200, null),
    ], isFirst: false);
    await tester.pumpWidget(
      app(
        DocxView(
          blocks: [
            // Narrower than its cell, and wider.
            row([
              text('a', '', [DocImage(png, 40, 40)]),
            ]),
            row([
              text('c', '', [DocImage(png, 2000, 1000)]),
            ]),
            text('d', 'pastda'),
          ],
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    final pictures = find.byType(Image);
    final small = tester.getRect(pictures.first);
    final large = tester.getRect(pictures.last);
    expect(small.width, small.height);
    expect(large.width, closeTo(large.height * 2, 0.1));
    expect(large.top, closeTo(small.bottom, 12));
    final below = tester.getRect(find.text('pastda', findRichText: true));
    expect(below.top, closeTo(large.bottom, 12));
  });

  Future<TableView> table(WidgetTester tester, Workbook workbook) async {
    await tester.pumpWidget(app(XlsxView(workbook: workbook)));
    return tester.widget<TableView>(find.byType(TableView));
  }

  int rowsOf(TableView view) =>
      (view.delegate as TableCellBuilderDelegate).rowCount!;
  int columnsOf(TableView view) =>
      (view.delegate as TableCellBuilderDelegate).columnCount!;

  testWidgets('a far cell does not make a table of a million rows', (
    tester,
  ) async {
    final path = await tester.runAsync(
      () => makeXlsx(
        folder,
        rows:
            '<row r="1">${inline('A1', 'bosh')}</row>'
            '<row r="1048576">${inline('XFD1048576', 'uzoq')}</row>',
      ),
    );
    final workbook = (await tester.runAsync(() => readXlsx(path!)))!;
    final view = await table(tester, workbook);
    expect(rowsOf(view), lessThanOrEqualTo(Sheet.maxShownRows + 1));
    expect(columnsOf(view), lessThanOrEqualTo(Sheet.maxShownColumns + 1));
    expect(await findInXlsx(workbook, RegExp('uzoq')), isEmpty);
    final copy = (await tester.runAsync(() => write(path!, {id('A2'): '1'})))!;
    expect(part(copy, 'xl/worksheets/sheet1.xml'), contains('XFD1048576'));
  });

  testWidgets('frozen rows and columns stay in place', (tester) async {
    String frozen(int columns, int rows, {String merge = ''}) =>
        '<sheetViews><sheetView workbookViewId="0"><pane xSplit="$columns" '
        'ySplit="$rows" state="frozen"/></sheetView></sheetViews>';
    Future<Workbook> read(String before, [String after = '']) async {
      final path = await makeXlsx(
        folder,
        before: before,
        rows:
            '<row r="1">${inline('A1', 'nom')}</row>'
            '<row r="80">${inline('F80', 'oxiri')}</row></sheetData>$after<sheetData>',
      );
      return readXlsx(path);
    }

    var workbook = (await tester.runAsync(() => read(frozen(1, 2))))!;
    var view = await table(tester, workbook);
    expect((view.delegate as TableCellBuilderDelegate).pinnedRowCount, 3);
    expect((view.delegate as TableCellBuilderDelegate).pinnedColumnCount, 2);
    await tester.drag(find.byType(TableView), const Offset(0, -2000));
    await tester.pumpAndSettle();
    expect(find.text('nom'), findsOneWidget);

    // More than half of the screen is not frozen: the rest must still move.
    workbook = (await tester.runAsync(() => read(frozen(0, 70))))!;
    view = await table(tester, workbook);
    expect(
      (view.delegate as TableCellBuilderDelegate).pinnedRowCount,
      lessThan(20),
    );

    // A merged area cannot be cut in two.
    workbook = (await tester.runAsync(
      () => read(
        frozen(0, 2),
        '<mergeCells><mergeCell ref="A2:A4"/></mergeCells>',
      ),
    ))!;
    view = await table(tester, workbook);
    expect(tester.takeException(), isNull);
    expect((view.delegate as TableCellBuilderDelegate).pinnedRowCount, 2);
  });
}
