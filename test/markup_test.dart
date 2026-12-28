import 'dart:io';

import 'package:doc_viewer/features/pdf_markup/mark.dart';
import 'package:doc_viewer/features/editing/edited_copy.dart';
import 'package:doc_viewer/features/pdf_markup/markup_session.dart';
import 'package:doc_viewer/features/pdf_markup/signature.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Two lines of ten characters, 10 wide and 12 high, at y = 100 and y = 120.
final characters = [
  for (final top in [100.0, 120.0])
    for (var i = 0; i < 10; i++) Rect.fromLTWH(50 + i * 10, top, 10, 12),
];

final drawing = [
  [const Offset(10, 20), const Offset(110, 70)],
];

void main() {
  test('names of copies count up', () {
    expect(copyName('plan.pdf', []), 'plan (1).pdf');
    expect(copyName('plan (1).pdf', ['plan (1).pdf']), 'plan (2).pdf');
    expect(copyName('act (2024).pdf', []), 'act (2024) (1).pdf');
  });

  test('the marker takes whole lines of text', () {
    final rows = textBetween(
      characters,
      const Offset(75, 105),
      const Offset(85, 125),
    );
    expect(rows, [
      const Rect.fromLTRB(70, 100, 150, 112),
      const Rect.fromLTRB(50, 120, 90, 132),
    ]);
    final backwards = textBetween(
      characters,
      const Offset(85, 125),
      const Offset(75, 105),
    );
    expect(backwards, rows);
  });

  test('no text under the finger, or two columns', () {
    const far = Offset(75, 300);
    expect(textBetween(characters, far, far), isEmpty);
    expect(textBetween([], far, far), isEmpty);
    final columns = [
      const Rect.fromLTWH(0, 0, 10, 10),
      const Rect.fromLTWH(200, 0, 10, 10),
    ];
    final rows = textBetween(columns, Offset.zero, const Offset(205, 5));
    expect(rows, columns);
  });

  test('marks: draw, undo, free line where there is no text', () async {
    final session = MarkupSession(loadCharacters: (_) async => characters);
    session.startLine(1, const Offset(55, 105));
    session.extendLine(const Offset(95, 105));
    await session.endLine();
    expect(session.marks.single.lineWidth, isNull);

    session.startLine(1, const Offset(55, 300));
    session.extendLine(const Offset(95, 300));
    await session.endLine();
    expect(session.marks.last.lineWidth, isNotNull);
    expect(session.marks.last.isHighlight, isTrue);

    session.selectTool(MarkupTool.pen);
    session.startLine(2, const Offset(5, 5));
    await session.endLine();
    expect(session.marks.last.shapes.single, hasLength(2));
    expect(session.marks.last.pageNumber, 2);

    session.startLine(2, const Offset(5, 5));
    session.cancelLine();
    expect(session.marks, hasLength(3));
    for (var i = 0; i < 3; i++) {
      session.undo();
    }
    expect(session.isEmpty, isTrue);
  });

  test('a page whose text cannot be read is marked by hand', () async {
    final session = MarkupSession(
      loadCharacters: (_) async => throw const FormatException('x'),
    );
    session.startLine(1, const Offset(5, 5));
    session.extendLine(const Offset(50, 5));
    await session.endLine();
    expect(session.marks.single.lineWidth, isNotNull);
  });

  test('a signature stays on the page and keeps its shape', () {
    const page = Size(600, 800);
    final signature = Signature.fromDrawing(drawing)!;
    final session = MarkupSession(loadCharacters: (_) async => []);
    session.placeSignature(signature, 3, Offset.zero & page);
    session.moveSignature(const Offset(5000, 5000), page);
    expect(session.placed!.box.bottomRight, const Offset(600, 800));
    session.moveSignature(const Offset(-5000, -5000), page);
    session.resizeSignature(5000, page);
    final box = session.placed!.box;
    expect(box.width, 600);
    expect(
      box.width / box.height,
      moreOrLessEquals(signature.size.aspectRatio),
    );

    session.fixSignature();
    expect(session.placed, isNull);
    expect(session.marks.single.pageNumber, 3);
    session.undo();
    expect(session.isEmpty, isTrue);
  });

  test('the signature is remembered; nothing drawn is no signature', () async {
    expect(Signature.fromDrawing([]), isNull);
    final dir = Directory.systemTemp.createTempSync('signature');
    addTearDown(() => dir.deleteSync(recursive: true));
    final store = SignatureStore(parent: () async => dir);
    expect(await store.load(), isNull);
    final signature = Signature.fromDrawing(drawing)!;
    await store.save(signature);
    final loaded = (await store.load())!;
    expect(loaded.size, signature.size);
    expect(loaded.lines, signature.lines);
    File('${dir.path}/signature.json').writeAsStringSync('{');
    expect(await store.load(), isNull);
  });
}
