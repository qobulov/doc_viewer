import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:doc_viewer/features/office/docx_reader.dart';
import 'package:doc_viewer/features/office/old/compound_file.dart';
import 'package:doc_viewer/features/office/old/doc_reader.dart';
import 'package:doc_viewer/features/office/old/xls_reader.dart';
import 'package:doc_viewer/features/office/xlsx/workbook.dart';
import 'package:doc_viewer/features/office/xlsx/xlsx_reader.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

/// The old files were made by LibreOffice from the new ones.
void main() {
  String textOf(DocBlock block) => switch (block) {
    // The two formats have different signs for a new line.
    DocParagraph() =>
      block.text.marker + block.text.text.replaceAll(RegExp(r'\s'), ' '),
    DocRow() => [
      for (final cell in block.cells) cell.blocks.map(textOf).join('/'),
    ].join('|'),
    DocBoxes() => block.boxes.expand((box) => box.blocks).map(textOf).join('|'),
  };

  test('DOC has the text, lists and tables of the DOCX', () async {
    final old = await readDoc('test/office/namuna.doc');
    final blocks = await readDocx('test/office/namuna.docx');
    expect(old.map(textOf), blocks.map(textOf));
  });

  test('DOC keeps the look and the pictures', () async {
    final blocks = await readDoc('test/office/namuna.doc');
    final [title, text, ...] = blocks.whereType<DocParagraph>().toList();
    expect(title.text.align, TextAlign.center);
    expect(title.text.looks.single.size, 26);
    expect(text.text.looks[1].bold, isTrue);
    expect(text.text.looks[3].color, const Color(0xFFC80000));
    final image = blocks
        .whereType<DocParagraph>()
        .expand((block) => block.images)
        .first;
    expect((image.width, image.height), (216, 108));
    expect(image.bytes.sublist(1, 4), 'PNG'.codeUnits);
  });

  test('XLS has the cells of the XLSX', () async {
    final old = await readXls('test/office/namuna.xls');
    final workbook = await readXlsx('test/office/namuna.xlsx');
    for (final (index, sheet) in workbook.sheets.indexed) {
      final other = old.sheets[index];
      expect(other.name, sheet.name);
      expect(other.merged, sheet.merged);
      expect(other.columnCount, sheet.columnCount);
      for (final MapEntry(:key, value: cell) in sheet.cells.entries) {
        final style = workbook.styleOf(cell);
        final oldStyle = old.styleOf(other.cells[key]);
        final place = '${sheet.name} ${Sheet.placeOf(key)}';
        expect(other.cells[key]?.value, cell.value, reason: place);
        expect(oldStyle.isBold, style.isBold, reason: place);
        expect(oldStyle.fill, style.fill, reason: place);
        expect(
          oldStyle.format.show(cell.value, from1904: false),
          style.format.show(cell.value, from1904: false),
          reason: place,
        );
      }
    }
  });

  test('a new file with an old name opens too', () async {
    expect(await readDoc('test/office/namuna.docx'), isNotEmpty);
    expect((await readXls('test/office/namuna.xlsx')).sheets, isNotEmpty);
  });

  test('damaged files end with an error or a part of the text', () {
    final random = Random(1);
    void damage(String path, void Function(CompoundFile) read) {
      final bytes = File(path).readAsBytesSync();
      for (var i = 0; i < 400; i++) {
        final damaged = Uint8List.fromList(
          i.isEven ? bytes : bytes.sublist(0, random.nextInt(bytes.length)),
        );
        for (var j = 0; j < 20 && damaged.isNotEmpty; j++) {
          damaged[random.nextInt(damaged.length)] = random.nextInt(256);
        }
        try {
          read(CompoundFile(damaged));
        } on Exception {
          continue;
        } on RangeError {
          continue;
        }
      }
    }

    damage('test/office/namuna.doc', (file) => DocReader(file).read());
    damage('test/office/namuna.xls', (file) => XlsReader(file).read());
  }, timeout: const Timeout(Duration(seconds: 30)));
}
