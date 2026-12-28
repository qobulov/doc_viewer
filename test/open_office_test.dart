import 'dart:io';

import 'package:doc_viewer/features/office/docx_reader.dart';
import 'package:doc_viewer/features/office/old/ppt_reader.dart';
import 'package:doc_viewer/features/office/open/odp_reader.dart';
import 'package:doc_viewer/features/office/open/ods_reader.dart';
import 'package:doc_viewer/features/office/open/odt_reader.dart';
import 'package:doc_viewer/features/office/open/rtf_reader.dart';
import 'package:doc_viewer/features/office/pptx_reader.dart';
import 'package:doc_viewer/features/office/protected_office.dart';
import 'package:doc_viewer/features/office/styled_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const folder = 'test/office';

/// All samples were saved from the same document.
void expectSample(List<DocBlock> blocks) {
  final paragraphs = blocks.whereType<DocParagraph>().toList();
  expect(paragraphs.first.text.text, 'Shartnoma №15');
  expect(paragraphs.first.text.align, TextAlign.center);
  expect(paragraphs.first.text.firstLook.size, 26);
  final looks = paragraphs[1].text.looks;
  expect(looks.any((look) => look.bold ?? false), isTrue);
  expect(looks.any((look) => look.color == const Color(0xFFC80000)), isTrue);
  expect(
    [for (final paragraph in paragraphs.skip(3).take(5)) paragraph.text.marker],
    ['1.', '2.', '3.', '•', '•'],
  );
  expect(paragraphs.expand((paragraph) => paragraph.images), hasLength(1));
  final rows = blocks.whereType<DocRow>().toList();
  expect(rows, hasLength(5));
  expect(rows.first.cells, hasLength(3));
  expect(rows[3].cells, hasLength(1));
}

void expectSlides(List<Slide> slides) {
  expect(slides, hasLength(3));
  expect(slides.first.size, const Size(720, 540));
  final [title, list] = slides[1].shapes;
  expect(title.text.paragraphs.single.text, 'Reja');
  expect(title.text.paragraphs.single.firstLook.size, 44);
  expect(
    [for (final paragraph in list.text.paragraphs) paragraph.firstLook.size],
    [32, 28, 32],
  );
  final shapes = slides[2].shapes;
  expect(shapes[1].outline.name, 'roundRect');
  expect(shapes[1].fill, const Color(0xFF1E785A));
  expect(shapes[2].outline.name, 'ellipse');
  expect(shapes[2].fill, isNotNull);
  expect(shapes.where((shape) => shape.image != null), hasLength(1));
}

void testProtected(String source) {
  test('$source opens with its password only', () async {
    final target = await Directory.systemTemp.createTemp();
    addTearDown(() => target.delete(recursive: true));
    final unlocked = '${target.path}/file';
    expect(await isProtectedOffice(source), isTrue);
    expect(await isProtectedOffice('$folder/namuna.xlsx'), isFalse);
    expect(await isProtectedOffice('$folder/namuna.xls'), isFalse);
    expect(await unlockOffice(source, unlocked, 'boshqa'), isFalse);
    expect(File(unlocked).existsSync(), isFalse);
    expect(await unlockOffice(source, unlocked, 'sinov1'), isTrue);
    expect(
      await File(unlocked).readAsBytes(),
      await File('$folder/namuna.xlsx').readAsBytes(),
    );
  });
}

void main() {
  test('RTF', () async => expectSample(await readRtf('$folder/namuna.rtf')));
  test('ODT', () async => expectSample(await readOdt('$folder/namuna.odt')));
  test('ODP', () async => expectSlides(await readOdp('$folder/namuna.odp')));
  test('PPT', () async => expectSlides(await readPpt('$folder/namuna.ppt')));

  test('ODS: numbers, dates and codes as they were shown', () async {
    final workbook = await readOds('$folder/namuna.ods');
    // A date is made smaller, not cut off, when its column is narrow.
    bool isNumber(Object value) => workbook
        .styleOf(
          workbook.sheets.first.cells.values.firstWhere(
            (cell) => cell.value == value,
          ),
        )
        .isNumber;
    expect(isNumber('22.12.2026'), isTrue);
    expect(isNumber('Noutbuk'), isFalse);
    expect(
      [for (final sheet in workbook.sheets) sheet.name],
      ['Savdo', 'Hisobot'],
    );
    final values = [
      for (final cell in workbook.sheets.first.cells.values) cell.value,
    ];
    expect(values, containsAll([10, '22.12.2026', '007', '+998901234567']));
    expect(workbook.sheets.first.merged, hasLength(1));
  });

  test('a cut file is damaged, not an endless loop', () async {
    final target = await Directory.systemTemp.createTemp();
    addTearDown(() => target.delete(recursive: true));
    for (final (name, read) in [
      ('namuna.ppt', readPpt),
      ('namuna.odt', readOdt),
      ('namuna.ods', readOds),
      ('namuna.odp', readOdp),
    ]) {
      final bytes = await File('$folder/$name').readAsBytes();
      final cut = File('${target.path}/$name');
      await cut.writeAsBytes(bytes.sublist(0, bytes.length ~/ 3));
      await expectLater(read(cut.path), throwsA(anything), reason: name);
    }
    final rtf = await File('$folder/namuna.rtf').readAsBytes();
    final cut = File('${target.path}/namuna.rtf');
    await cut.writeAsBytes(rtf.sublist(0, rtf.length ~/ 3));
    await readRtf(cut.path);
  });

  for (final name in ['parolli.xlsx', 'parolli2007.xlsx']) {
    testProtected('$folder/$name');
  }

  test('colors of a dark page: readable, with the same hue', () {
    double light(Color color) => color.computeLuminance();
    Color night(Color color) => pageColor(color, isNight: true);
    expect(pageColor(Colors.red, isNight: false), Colors.red);
    expect(light(night(Colors.white)), lessThan(0.02));
    for (final text in const [
      Colors.black,
      Color(0xFF0000FF),
      Color(0xFFC80000),
    ]) {
      expect(light(night(text)), greaterThan(0.18), reason: '$text');
    }
    final red = night(const Color(0xFFC80000));
    expect(red.r, greaterThan(red.g));
    expect(red.r, greaterThan(red.b));
  });
}
