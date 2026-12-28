import 'package:doc_viewer/features/file_manager/local_file.dart';
import 'package:doc_viewer/features/office/docx_reader.dart';
import 'package:doc_viewer/features/office/docx_view.dart';
import 'package:doc_viewer/features/office/office_editing.dart';
import 'package:doc_viewer/features/office/office_viewer.dart';
import 'package:doc_viewer/features/office/pptx_reader.dart';
import 'package:doc_viewer/features/office/pptx_view.dart';
import 'package:doc_viewer/features/office/styled_text.dart';
import 'package:doc_viewer/features/office/xlsx/workbook.dart';
import 'package:doc_viewer/features/office/xlsx/xlsx_reader.dart';
import 'package:doc_viewer/features/office/xlsx/xlsx_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_recent_files.dart';

const word = 'test/office/namuna.docx';
const excel = 'test/office/namuna.xlsx';

void main() {
  /// Shows a document that is already read.
  Future<void> show<T extends Object>(
    WidgetTester tester,
    String path,
    T document,
    Widget Function(T, OfficeEditing?, OfficeSearch) view,
    Future<List<String>> Function(T, RegExp) find,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: OfficeViewer<T>(
          file: LocalFile(name: path.split('/').last, path: path, size: 1),
          recent: FakeRecentFiles(),
          hint: (_) => 'hint',
          read: (_) => Future.value(document),
          write: ({required source, required target, required texts}) async {},
          find: find,
          show: view,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('Word: change a text, undo, discard', (tester) async {
    final blocks = (await tester.runAsync(() => readDocx(word)))!;
    await show<List<DocBlock>>(
      tester,
      word,
      blocks,
      (blocks, editing, search) =>
          DocxView(blocks: blocks, editing: editing, search: search),
      findInDocx,
    );
    await tester.tap(find.byTooltip('Edit'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Shartnoma №15', findRichText: true));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Shartnoma №99');
    await tester.tap(find.byTooltip('Done'));
    await tester.pumpAndSettle();
    expect(find.text('Shartnoma №99', findRichText: true), findsOneWidget);
    await tester.tap(find.byTooltip('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Shartnoma №15', findRichText: true), findsOneWidget);
    await tester.tap(find.byType(CloseButton));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Edit'), findsOneWidget);
  });

  testWidgets('typed text is not lost without the button', (tester) async {
    final blocks = (await tester.runAsync(() => readDocx(word)))!;
    await show<List<DocBlock>>(
      tester,
      word,
      blocks,
      (blocks, editing, search) =>
          DocxView(blocks: blocks, editing: editing, search: search),
      findInDocx,
    );
    await tester.tap(find.byTooltip('Edit'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Shartnoma №15', findRichText: true));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Shartnoma №99');
    await tester.pump();
    // Leaving asks first.
    await tester.tap(find.byType(CloseButton));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tap(find.byType(FilledButton).last);
    await tester.pumpAndSettle();
    // Undo takes it back, in the field too.
    await tester.tap(find.byTooltip('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Shartnoma №99', findRichText: true), findsNothing);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'Shartnoma №15',
    );
  });

  testWidgets('PowerPoint: slides are drawn', (tester) async {
    final slides = (await tester.runAsync(
      () => readPptx('test/office/namuna.pptx'),
    ))!;
    await show<List<Slide>>(
      tester,
      'namuna.pptx',
      slides,
      (slides, editing, search) =>
          PptxView(slides: slides, editing: editing, search: search),
      findInPptx,
    );
    expect(find.text('Loyiha taqdimoti', findRichText: true), findsOneWidget);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -1300));
    await tester.pumpAndSettle();
    final cells = [
      for (final text in ['1-1', '2-1'])
        tester.getTopLeft(find.text(text, findRichText: true)).dy,
    ];
    expect(cells[1] - cells[0], greaterThan(20));
  });

  testWidgets('Excel: a new number changes the sum', (tester) async {
    final workbook = (await tester.runAsync(() => readXlsx(excel)))!;
    tester.view.physicalSize = const Size(2400, 2400);
    addTearDown(tester.view.reset);
    await show<Workbook>(
      tester,
      excel,
      workbook,
      (workbook, editing, search) =>
          XlsxView(workbook: workbook, editing: editing, search: search),
      findInXlsx,
    );
    expect(find.text('20.12.2026'), findsNothing);
    expect(find.text('22.12.2026'), findsOneWidget);
    expect(find.text('10'), findsWidgets);
    await tester.tap(find.byTooltip('Edit'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('12\u00A0000\u00A0000.00'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, '12000000'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '1000');
    await tester.tap(find.byTooltip('Done'));
    await tester.pumpAndSettle();
    expect(find.text('1\u00A0800.00'), findsOneWidget);
    await tester.tap(find.text('Hisobot'));
    await tester.pumpAndSettle();
    expect(find.text('Umumiy'), findsOneWidget);
    // VLOOKUP is left to Excel.
    expect(find.text('…'), findsOneWidget);
  });

  Future<void> showExcel(WidgetTester tester) async {
    final workbook = (await tester.runAsync(() => readXlsx(excel)))!;
    await show<Workbook>(
      tester,
      excel,
      workbook,
      (workbook, editing, search) =>
          XlsxView(workbook: workbook, editing: editing, search: search),
      findInXlsx,
    );
  }

  testWidgets('Excel: one cell after the other', (tester) async {
    await showExcel(tester);
    await tester.tap(find.byTooltip('Edit'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Noutbuk'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Telefonlar');
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, 'Sichqoncha'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Qulflar');
    await tester.tap(find.byTooltip('Next to the right'));
    await tester.pumpAndSettle();
    // The number has a keyboard with digits, and letters on request.
    TextField field() => tester.widget(find.byType(TextField));
    expect(field().controller!.text, '5');
    expect(field().controller!.selection.end, 1);
    expect(field().keyboardType, isNot(TextInputType.text));
    await tester.tap(find.byTooltip('Letters'));
    await tester.pumpAndSettle();
    expect(field().keyboardType, TextInputType.text);
    expect(find.text('Telefonlar'), findsOneWidget);
    expect(find.text('Qulflar'), findsOneWidget);
    // Far below the last row the table grows with the user. C10 is left out,
    // it is covered by a merged area.
    for (var i = 0; i < 45; i++) {
      await tester.tap(find.byTooltip('Next below'));
      await tester.pumpAndSettle();
    }
    expect(find.text('C49'), findsOneWidget);
    expect(find.text('49'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Excel: search over all sheets', (tester) async {
    await showExcel(tester);
    await tester.tap(find.byTooltip('Search'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '12000000');
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(find.text('1 / 1'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'umumiy');
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(find.text('1 / 1'), findsOneWidget);
    expect(find.text('Umumiy'), findsOneWidget);
  });

  testWidgets('Excel: two fingers make it larger', (tester) async {
    await showExcel(tester);
    final before = tester.getSize(find.text('Noutbuk'));
    final center = tester.getCenter(find.byType(XlsxView));
    final one = await tester.startGesture(center - const Offset(40, 0));
    final two = await tester.startGesture(center + const Offset(40, 0));
    await two.moveBy(const Offset(40, 0));
    await tester.pump();
    await one.up();
    await two.up();
    await tester.pumpAndSettle();
    final after = tester.getSize(find.text('Noutbuk'));
    expect(after.height / before.height, closeTo(1.5, 0.1));
  });

  testWidgets('Word: search, and the place stays', (tester) async {
    final blocks = <DocBlock>[
      for (var i = 0; i < 400; i++)
        DocParagraph(
          StyledParagraph(
            id: 'p#$i',
            pieces: ['Band $i matni'],
            looks: const [RunLook(size: 11)],
          ),
          const [],
          4,
        ),
    ];
    await show<List<DocBlock>>(
      tester,
      word,
      blocks,
      (blocks, editing, search) =>
          DocxView(blocks: blocks, editing: editing, search: search),
      findInDocx,
    );
    await tester.tap(find.byTooltip('Search'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'BAND 30');
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(find.text('1 / 11'), findsOneWidget);
    await tester.tap(find.byTooltip('Next match'));
    await tester.pumpAndSettle();
    final found = find.text('Band 300 matni', findRichText: true);
    expect(found, findsOneWidget);
    await tester.tap(find.byTooltip('Close search'));
    await tester.pumpAndSettle();
    expect(found, findsOneWidget);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -90));
    await tester.pumpAndSettle();
    final other = find.text('Band 310 matni', findRichText: true);
    final place = tester.getTopLeft(other);
    await tester.tap(find.byTooltip('Edit'));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(other), place);

    // The text between the fingers stays between them.
    final at = tester.getCenter(other);
    final one = await tester.startGesture(at - const Offset(40, 0));
    final two = await tester.startGesture(at + const Offset(40, 0));
    for (var i = 0; i < 5; i++) {
      await two.moveBy(const Offset(12, 0));
      await tester.pump();
    }
    await one.up();
    await two.up();
    await tester.pumpAndSettle();
    expect((tester.getCenter(other).dy - at.dy).abs(), lessThan(15));
  });
}
