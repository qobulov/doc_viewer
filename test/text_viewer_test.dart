import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:doc_viewer/features/file_manager/local_file.dart';
import 'package:doc_viewer/features/viewer/text_lines.dart';
import 'package:doc_viewer/features/viewer/text_viewer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_recent_files.dart';

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('text'));
  tearDown(() => dir.deleteSync(recursive: true));

  Uint8List bytes(List<int> values) => Uint8List.fromList(values);

  test('decodes UTF-8 and Windows-1251', () {
    const text = 'Oʻzbekcha, русский';
    expect(decodeText(utf8.encode(text)), text);
    expect(
      decodeText(bytes([0xCF, 0xF0, 0xE8, 0xE2, 0xE5, 0xF2, 0x20, 0xB9, 0x31])),
      'Привет №1',
    );
    expect(decodeText(bytes([0xA8, 0xB8, 0xBF, 0x80, 0xFF])), 'ЁёїЂя');
  });

  test('one damaged byte does not change the encoding', () {
    final damaged = bytes([...utf8.encode('русский ' * 50), 0xFF]);
    expect(decodeText(damaged), startsWith('русский'));
  });

  test('splits long lines, but not an emoji', () {
    final line = '${'a' * (maxLineLength - 1)}😀b';
    final parts = splitLines('x\r\n$line');
    expect(parts.first, 'x');
    expect(parts.skip(1).join(), line);
    expect(parts.last, '😀b');
  });

  test('shows the whole lines at the start of a very large file', () async {
    final line = '${'a' * 127}\n';
    final big = File('${dir.path}/big.txt')
      ..writeAsStringSync(line * (maxTextBytes ~/ 128 + 5));
    final lines = await readLines(big.path);
    expect(lines, hasLength(maxTextBytes ~/ 128));
    expect(lines.last, hasLength(127));
  });

  test('reads UTF-16 and a single letter of Windows-1251', () {
    expect(decodeText(bytes([0xFF, 0xFE, 0x41, 0x00, 0x3F, 0x04])), 'Aп');
    expect(decodeText(bytes([0xFE, 0xFF, 0x00, 0x41, 0x04, 0x3F])), 'Aп');
    final english = [...ascii.encode('text ' * 100), 0xE0];
    expect(decodeText(bytes(english)), endsWith('text а'));
  });

  test('search ignores case and special characters', () async {
    final lines = ['Салом', 'a+b', 'салом A+B'];
    expect(await findLines(lines, 'САЛОМ'), [0, 2]);
    expect(await findLines(lines, 'a+b'), [1, 2]);
  });

  testWidgets('search jumps to a far line, back closes it', (tester) async {
    final file = File(
      '${dir.path}/a.txt',
    )..writeAsStringSync([for (var i = 0; i < 5000; i++) 'line $i'].join('\n'));
    Future<void> settle() async {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)),
      );
      await tester.pumpAndSettle();
    }

    await tester.pumpWidget(
      MaterialApp(
        home: TextViewer(
          file: LocalFile(name: 'a.txt', path: file.path, size: 1),
          recent: FakeRecentFiles(),
        ),
      ),
    );
    await settle();
    expect(find.text('line 0', findRichText: true), findsOneWidget);

    await tester.tap(find.byTooltip('Search'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'LINE 45');
    await tester.pump(const Duration(milliseconds: 400));
    await settle();
    expect(find.text('1 / 111'), findsOneWidget);
    await tester.tap(find.byTooltip('Previous match'));
    await tester.pumpAndSettle();
    expect(find.text('111 / 111'), findsOneWidget);
    expect(find.text('line 4599', findRichText: true), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('a.txt'), findsOneWidget);
    expect(find.text('line 4599', findRichText: true), findsOneWidget);
  });
}
