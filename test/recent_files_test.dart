import 'dart:io';

import 'package:doc_viewer/features/file_manager/local_file.dart';
import 'package:doc_viewer/features/file_manager/recent_files.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('recent'));
  tearDown(() => dir.deleteSync(recursive: true));

  RecentFiles open() => RecentFiles(parent: () async => dir);

  var nextCopy = 0;
  LocalFile copyOf(String name, {int? size}) {
    final file = File('${dir.path}/copy${nextCopy++}')..writeAsStringSync(name);
    return LocalFile(
      name: name,
      path: file.path,
      size: size ?? file.lengthSync(),
    );
  }

  int keptCopies() => Directory('${dir.path}/recent').listSync().length - 1;

  test('files and the page are there after a restart', () async {
    final recent = open();
    await recent.add(copyOf('a.pdf'));
    final book = await recent.add(copyOf('b.pdf'));
    await recent.savePage(book, 7);

    final files = await open().all();
    expect(files.map((f) => f.name), ['b.pdf', 'a.pdf']);
    expect(files.first.page, 7);
    expect(File(files.first.path).readAsStringSync(), 'b.pdf');
  });

  test('the same document again: one copy, first, on its page', () async {
    final recent = open();
    await recent.savePage(await recent.add(copyOf('a.pdf')), 5);
    await recent.add(copyOf('b.pdf'));
    final again = await recent.add(copyOf('a.pdf'));
    expect(again.page, 5);
    expect((await recent.all()).map((f) => f.name), ['a.pdf', 'b.pdf']);
    expect(keptCopies(), 2);
    // Opened from the list itself.
    await recent.add((await recent.all()).last);
    expect((await recent.all()).first.name, 'b.pdf');
    expect(File((await recent.all()).first.path).existsSync(), isTrue);
  });

  test('old files are dropped by number and by size', () async {
    final recent = open();
    for (var i = 0; i < RecentFiles.maxFiles + 2; i++) {
      await recent.add(copyOf('$i.txt'));
    }
    expect(await recent.all(), hasLength(RecentFiles.maxFiles));
    expect(keptCopies(), RecentFiles.maxFiles);
    await recent.add(copyOf('huge.pdf', size: RecentFiles.maxBytes + 1));
    // It does not push out the others.
    final names = (await recent.all()).map((f) => f.name);
    expect(names, hasLength(RecentFiles.maxFiles));
    expect(names.first, 'huge.pdf');
  });

  test('the same name and size at another place is another file', () async {
    final recent = open();
    LocalFile at(String uri) {
      final file = copyOf('a.pdf');
      return LocalFile(name: file.name, path: file.path, size: 5, uri: uri);
    }

    await recent.add(at('file:///one/a.pdf'));
    await recent.add(at('file:///two/a.pdf').copyWith(modified: 7000));
    await recent.add(at('file:///one/a.pdf'));
    final files = await open().all();
    expect(files.map((f) => f.uri), ['file:///one/a.pdf', 'file:///two/a.pdf']);
    expect(files.last.modified, 7000);
  });

  test('opens with a damaged list, a missing copy and leftovers', () async {
    final recent = open();
    final gone = await recent.add(copyOf('gone.pdf'));
    await recent.add(copyOf('a.pdf'));
    File(gone.path).deleteSync();
    File('${dir.path}/recent/leftover').writeAsStringSync('x');
    expect((await open().all()).single.name, 'a.pdf');
    expect(keptCopies(), 1);

    File('${dir.path}/recent/index.json').writeAsStringSync('[{"na');
    expect(await open().all(), isEmpty);
  });

  test('removing deletes the copy', () async {
    final recent = open();
    final file = await recent.add(copyOf('a.pdf'));
    await recent.closed();
    await recent.remove(file);
    expect(await open().all(), isEmpty);
    expect(File(file.path).existsSync(), isFalse);
  });
}
