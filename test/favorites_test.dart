import 'dart:io';

import 'package:doc_viewer/app/app.dart';
import 'package:doc_viewer/features/file_manager/favorites.dart';
import 'package:doc_viewer/features/file_manager/folder_entry.dart';
import 'package:doc_viewer/features/file_manager/local_file.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_folder_store.dart';
import 'fake_incoming_files.dart';
import 'fake_recent_files.dart';

FolderEntry onDevice(FileSystemEntity entity) => FolderEntry(
  uri: entity.uri.toString(),
  name: entity.uri.pathSegments.lastWhere((part) => part.isNotEmpty),
  isFolder: entity is Directory,
);

List<String> names(Favorites favorites) => [
  for (final entry in favorites.shown) entry.name,
];

Future<void> tap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  group('store', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    late Directory dir;
    setUp(() {
      dir = Directory.systemTemp.createTempSync('favorites');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'),
            (_) async => dir.path,
          );
    });
    tearDown(() => dir.deleteSync(recursive: true));

    test('stay after a restart, in the order they were added', () async {
      final favorites = await Favorites.load();
      await favorites.add(folder('Books'));
      await favorites.add(entry('a.pdf', size: 5));
      await favorites.add(entry('a.pdf', size: 5));
      final again = await Favorites.load();
      expect(names(again), ['Books', 'a.pdf']);
      expect(again.shown.first.isFolder, isTrue);
      expect(again.shown.last.size, 5);
    });

    test('a damaged list does not stop the app', () async {
      File('${dir.path}/favorites.json').writeAsStringSync('[{');
      expect((await Favorites.load()).shown, isEmpty);
    });

    test('a file of another app is copied, and deleted later', () async {
      final sent = File('${dir.path}/sent')..writeAsStringSync('salom');
      final file = LocalFile(name: 'xat.txt', path: sent.path, size: 5);
      final favorites = await Favorites.load();
      await favorites.addFile(file);
      sent.deleteSync();
      final kept = favorites.entryOf(file)!;
      final copy = File.fromUri(Uri.parse(kept.uri));
      expect(copy.readAsStringSync(), 'salom');

      final index = await favorites.remove(kept);
      expect(favorites.entryOf(file), isNull);
      // Until the next start it can come back.
      await favorites.insert(index, kept);
      await Favorites.load();
      expect(copy.existsSync(), isTrue);
      await favorites.remove(kept);
      await Favorites.load();
      expect(copy.existsSync(), isFalse);
    });

    test('follows new names and hides what is not there', () async {
      final books = Directory('${dir.path}/Eski kitoblar')..createSync();
      final file = File('${books.path}/a.txt')..writeAsStringSync('1');
      final other = File('${dir.path}/Eski')..writeAsStringSync('1');
      final favorites = await Favorites.load();
      for (final entity in [books, file, other]) {
        await favorites.add(onDevice(entity));
      }
      final old = onDevice(books);
      final renamed = onDevice(books.renameSync('${dir.path}/Yangi'));
      await favorites.renamed(old, renamed);
      final moved = File('${dir.path}/Yangi/a.txt')..writeAsStringSync('123');
      await favorites.refresh();
      expect(names(favorites), ['Yangi', 'a.txt', 'Eski']);
      expect(favorites.shown[1].uri, moved.uri.toString());
      expect(favorites.shown[1].size, 3);

      other.deleteSync();
      await favorites.refresh();
      expect(names(favorites), ['Yangi', 'a.txt']);
      await favorites.deleted(renamed);
      expect(favorites.shown, isEmpty);
    });

    test('a signature key is not copied into the app', () {
      final key = LocalFile(name: 'kalit.pfx', path: '/x', size: 1);
      expect(Favorites.canHold(key), isFalse);
    });
  });

  testWidgets('a star in a folder puts the file on the home screen', (
    tester,
  ) async {
    await tester.pumpWidget(
      DocumentViewerApp(
        recent: FakeRecentFiles(),
        incoming: FakeIncomingFiles(),
        folders: FakeFolderStore([entry('a.dwg', size: 2048), entry('b.dwg')]),
        pickFile: () async => null,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Favorites'), findsNothing);
    await tap(tester, find.text('Books'));
    await tester.longPress(find.text('a.dwg'));
    await tester.pumpAndSettle();
    await tap(tester, find.byTooltip('More'));
    await tap(tester, find.text('Add to favorites'));
    expect(find.bySemanticsLabel(RegExp('Favorite')), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Favorites'), findsOneWidget);
    expect(find.text('DWG · 2.0 KB'), findsOneWidget);

    // It opens from there, and its star is on.
    await tap(tester, find.text('a.dwg'));
    expect(find.text('DWG file'), findsOneWidget);
    await tap(tester, find.byTooltip('Remove from favorites').hitTestable());
    await tap(tester, find.byTooltip('Add to favorites').hitTestable());
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tap(tester, find.byTooltip('Remove from favorites'));
    expect(find.text('Favorites'), findsNothing);
    await tap(tester, find.text('Undo'));
    expect(find.text('a.dwg'), findsOneWidget);
  });

  testWidgets('the buttons fit a phone', (tester) async {
    tester.view.physicalSize = const Size(360, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      DocumentViewerApp(
        recent: FakeRecentFiles(),
        incoming: FakeIncomingFiles(),
        folders: FakeFolderStore([entry('a.dwg'), entry('b.dwg')]),
        pickFile: () async => null,
      ),
    );
    await tester.pumpAndSettle();
    await tap(tester, find.text('Books'));
    await tester.longPress(find.text('a.dwg'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Delete').hitTestable(), findsOneWidget);
    expect(find.text('1').hitTestable(), findsOneWidget);
    await tap(tester, find.byTooltip('Clear selection'));
    await tap(tester, find.text('a.dwg'));
    await tap(tester, find.byTooltip('More'));
    await tap(tester, find.text('Add to favorites'));
    await tap(tester, find.byTooltip('More'));
    expect(find.text('Remove from favorites'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
