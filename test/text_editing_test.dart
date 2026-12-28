import 'dart:convert';
import 'dart:io';

import 'package:doc_viewer/features/viewer/text_lines.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory folder;
  late File source;
  late String target;
  setUp(() {
    folder = Directory.systemTemp.createTempSync('text');
    source = File('${folder.path}/a.txt');
    target = '${folder.path}/b.txt';
  });
  tearDown(() => folder.deleteSync(recursive: true));

  test('changed lines keep the rest of the file as it is', () async {
    source.writeAsBytesSync([
      0xEF, 0xBB, 0xBF, //
      ...utf8.encode('bir\r\nikki\r\nuch\r\n'),
    ]);
    await writeChangedLines(
      source: source.path,
      target: target,
      changes: {1: 'IKKI o‘zgardi'},
    );
    expect(File(target).readAsBytesSync(), [
      0xEF, 0xBB, 0xBF, //
      ...utf8.encode('bir\r\nIKKI o‘zgardi\r\nuch\r\n'),
    ]);
  });

  test('a whole text keeps its kind of line ends', () async {
    source.writeAsStringSync('bir\r\nikki\r\n');
    expect(await readForEditing(source.path), 'bir\nikki\n');
    await writeText(
      source: source.path,
      target: target,
      text: 'bir\nyangi\nikki\n',
    );
    expect(File(target).readAsStringSync(), 'bir\r\nyangi\r\nikki\r\n');
  });

  test('a file keeps its encoding', () async {
    final files = {
      // Windows-1251 and both kinds of UTF-16.
      [0xEF, 0xF0, 0xE8, 0x0A]: [0xEF, 0xF0, 0xE0, 0x0A],
      [0xFF, 0xFE, 0x3F, 0x04, 0x0A, 0x00]: [
        0xFF, 0xFE, 0x3F, 0x04, 0x40, 0x04, 0x30, 0x04, 0x0A, 0x00, //
      ],
      [0xFE, 0xFF, 0x04, 0x3F, 0x00, 0x0A]: [
        0xFE, 0xFF, 0x04, 0x3F, 0x04, 0x40, 0x04, 0x30, 0x00, 0x0A, //
      ],
    };
    for (final MapEntry(key: before, value: after) in files.entries) {
      source.writeAsBytesSync(before);
      await writeText(source: source.path, target: target, text: 'пра\n');
      expect(File(target).readAsBytesSync(), after);
    }
    // No such letter in Windows-1251.
    source.writeAsBytesSync([0xEF, 0xF0, 0xE8]);
    await writeText(source: source.path, target: target, text: 'қ');
    expect(File(target).readAsStringSync(), 'қ');
  });

  test('a damaged text is not written, so nothing gets lost', () async {
    source.writeAsBytesSync([...utf8.encode('салом ' * 100), 0xFF, 0x0A]);
    await expectLater(
      readForEditing(source.path),
      throwsA(isA<DamagedTextException>()),
    );
  });
}
