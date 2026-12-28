import 'dart:io';

import 'package:doc_viewer/features/file_manager/device_storage.dart';
import 'package:doc_viewer/features/file_manager/folder_entry.dart';
import 'package:doc_viewer/features/viewer/text_lines.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory dir;
  late FolderEntry root;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('storage');
    File('${dir.path}/100% тест.yaml').writeAsStringSync('a: 1');
    File('${dir.path}/b.txt').writeAsStringSync('b');
    Directory('${dir.path}/Papka/Ichki').createSync(recursive: true);
    root = FolderEntry(
      uri: Uri.directory(dir.path).toString(),
      name: 'root',
      isFolder: true,
    );
  });
  tearDown(() => dir.deleteSync(recursive: true));

  Future<FolderEntry> find(String name) async =>
      (await DeviceStorage.list(root)).singleWhere((e) => e.name == name);

  test('lists files and folders with any name', () async {
    final file = await find('100% тест.yaml');
    expect((file.size, file.isFolder), (4, false));
    expect(DeviceStorage.pathOf(file), '${dir.path}/100% тест.yaml');
    expect((await find('Papka')).isFolder, isTrue);
  });

  test('renames, but never over another file', () async {
    final file = await find('100% тест.yaml');
    await expectLater(
      DeviceStorage.rename(file, 'b.txt'),
      throwsA(isA<FileSystemException>()),
    );
    expect(File('${dir.path}/b.txt').readAsStringSync(), 'b');
    await DeviceStorage.rename(file, 'yangi.yaml');
    expect((await find('yangi.yaml')).size, 4);
    await DeviceStorage.rename(await find('Papka'), 'Boshqa');
    await DeviceStorage.delete(await find('Boshqa'));
    expect(Directory('${dir.path}/Boshqa').existsSync(), isFalse);
  });

  test('a folder is inside itself and its parents only', () {
    expect(isInside('file:///a/Books/Old/', 'file:///a/Books/'), isTrue);
    expect(isInside('file:///a/Books2/', 'file:///a/Books/'), isFalse);
    expect(isInside('file:///x/Books/', 'file:///a/Books/'), isFalse);
  });

  test('text is told from other files', () {
    bool check(List<int> bytes) =>
        isTextFile((File('${dir.path}/x')..writeAsBytesSync(bytes)).path);
    expect(check('FROM golang:1.25\n\tRUN x'.codeUnits), isTrue);
    expect(check([0xCF, 0xF0, 0xE8, 0x0D, 0x0A]), isTrue);
    expect(check([0x50, 0x4B, 3, 4, 0, 0]), isFalse);
    expect(isTextFile('${dir.path}/none'), isFalse);
  });
}
