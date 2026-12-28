import 'dart:io';

import 'package:doc_viewer/features/file_manager/local_file.dart';
import 'package:doc_viewer/features/viewer/font_viewer.dart';
import 'package:doc_viewer/shared/kept_values.dart';
import 'package:doc_viewer/shared/temporary_files.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('only the newest places are kept, and they can be forgotten', () {
    final values = KeptValues()..set('bookTextSize', 130);
    LocalFile book(int i) => LocalFile(name: '$i.epub', path: '', size: i);
    for (var i = 0; i < 301; i++) {
      values.setPlace(book(i), i + 0.5);
    }
    expect(values.placeIn(book(0)), isNull);
    expect(values.placeIn(book(300)), 300.5);
    values.forgetPlaces();
    expect(values.placeIn(book(300)), isNull);
    expect(values.get<int>('bookTextSize'), 130);
  });

  test('copies of the last run are deleted, other files stay', () async {
    final home = Directory.systemTemp.createTempSync('cache');
    addTearDown(() => home.deleteSync(recursive: true));
    for (final path in [
      'folder_files/1/film.mp4',
      'archive_files/2/a.txt',
      'edited_12/a.pdf',
      'before123.tmp',
      'WebView/x',
      'edited_notes',
    ]) {
      File('${home.path}/$path').createSync(recursive: true);
    }
    await clearTemporaryFiles(parent: () async => home);
    final left = [
      for (final entity in home.listSync()) entity.path.split('/').last,
    ];
    expect(left, unorderedEquals(['WebView', 'edited_notes']));
  });

  test('a font must have all of its parts', () {
    final font = Uint8List(12 + 16 + 4);
    ByteData.sublistView(font)
      ..setUint32(0, 0x00010000)
      ..setUint16(4, 1)
      ..setUint32(12 + 8, 28)
      ..setUint32(12 + 12, 4);
    expect(isWholeFont(font), isTrue);
    expect(isWholeFont(Uint8List.sublistView(font, 0, 30)), isFalse);
    expect(isWholeFont(Uint8List(0)), isFalse);
    expect(isWholeFont(Uint8List(200)), isFalse);
  });
}
