import 'dart:convert';
import 'dart:io';

import 'package:doc_viewer/app/app.dart';
import 'package:doc_viewer/features/file_manager/device_storage.dart';
import 'package:doc_viewer/features/file_manager/favorites.dart';
import 'package:doc_viewer/features/file_manager/folder_store.dart';
import 'package:doc_viewer/features/file_manager/ios_folder_store.dart';
import 'package:doc_viewer/features/file_manager/local_file.dart';
import 'package:doc_viewer/features/file_manager/recent_files.dart';
import 'package:doc_viewer/shared/app_folder.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_folder_store.dart';
import 'fake_incoming_files.dart';
import 'fake_recent_files.dart';

void answerOn(String channel, Object? Function(MethodCall call) answer) =>
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          MethodChannel(channel),
          (call) async => answer(call),
        );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('ios'));
  tearDown(() => dir.deleteSync(recursive: true));

  group('an update moves the app', () {
    late Directory now;
    const old = '/var/mobile/Containers/Data/Application/OLD-1';
    setUp(() {
      now = Directory('${dir.path}/Containers/Data/Application/NEW-2/Library')
        ..createSync(recursive: true);
    });

    test('only paths of the app follow it', () {
      const current = '/var/mobile/Containers/Data/Application/NEW-2/Library';
      expect(
        movedWithApp('$old/Documents/a.pdf', current),
        '/var/mobile/Containers/Data/Application/NEW-2/Documents/a.pdf',
      );
      expect(
        movedWithApp('file://$old/Documents/a%20b.pdf', current),
        'file:///var/mobile/Containers/Data/Application/NEW-2/Documents/'
        'a%20b.pdf',
      );
      const cloud = 'file:///var/mobile/Library/Mobile%20Documents/a.pdf';
      expect(movedWithApp(cloud, current), cloud);
      const android = '/data/user/0/com.azizbek.doc_viewer/cache/recent/1';
      expect(movedWithApp(android, '/data/user/0/x/files'), android);
    });

    test('recent files and favorites are still there', () async {
      String before(String path) => path.replaceFirst('NEW-2', 'OLD-1');
      File('${now.path}/recent/7')
        ..createSync(recursive: true)
        ..writeAsStringSync('text');
      File('${now.path}/recent/index.json').writeAsStringSync(
        jsonEncode([
          {
            'name': 'a.txt',
            'path': before('${now.path}/recent/7'),
            'size': 4,
            'page': 1,
          },
        ]),
      );
      final files = await RecentFiles(parent: () async => now).all();
      expect(File(files.single.path).readAsStringSync(), 'text');

      final copy = File('${now.path}/favorites/9')..createSync(recursive: true);
      File('${now.path}/favorites.json').writeAsStringSync(
        jsonEncode([
          {
            'uri': before(copy.uri.toString()),
            'name': 'b.txt',
            'isFolder': false,
            'size': 0,
          },
        ]),
      );
      answerOn('plugins.flutter.io/path_provider', (_) => now.path);
      final favorites = await Favorites.load();
      await favorites.refresh();
      expect(favorites.shown.single.uri, copy.uri.toString());
      expect(copy.existsSync(), isTrue);
    });
  });

  test('folders: own, picked, changed by their paths', () async {
    final own = Directory('${dir.path}/Documents')..createSync();
    final picked = Directory('${dir.path}/Cloud')..createSync();
    Directory('${own.path}/.Trash').createSync();
    File('${own.path}/a.pdf').writeAsStringSync('pdf');
    final saved = <String>[];
    answerOn('doc_viewer/folders', (call) {
      switch (call.method) {
        case 'own':
          return {'path': own.path};
        case 'add':
          saved.add(picked.path);
          return {'path': picked.path, 'name': 'iCloud Drive'};
        case 'forget':
          saved.remove(call.arguments);
      }
      return [
        for (final path in saved) {'path': path, 'name': 'iCloud Drive'},
      ];
    });
    final store = IosFolderStore();
    final home = (await store.deviceFolders()).folders.single;
    expect(home.name, 'Doc Viewer');
    final file = (await store.list(home)).single;
    expect(file.name, 'a.pdf');

    final cloud = (await store.addFolder())!;
    expect((await store.savedFolders()).single.name, 'iCloud Drive');
    await store.copy(file, cloud, Stop());
    final copy = (await store.list(cloud)).single;
    expect(File(DeviceStorage.pathOf(copy)).readAsStringSync(), 'pdf');
    await store.forgetFolder(cloud);
    expect(await store.savedFolders(), isEmpty);
  });

  group('archives', () {
    late List<Map<String, Object>> entries;
    late List<MethodCall> calls;
    Object? Function(MethodCall call)? instead;

    Map<String, Object> entry(String path, {bool isProtected = false}) => {
      'index': 0,
      'path': path,
      'isFolder': false,
      'size': 1,
      'modified': 0,
      'isLocked': isProtected,
      'isProtected': isProtected,
    };

    setUp(() {
      calls = [];
      instead = null;
      answerOn('doc_viewer/archive', (call) {
        calls.add(call);
        return instead != null
            ? instead!(call)
            : call.method == 'list'
            ? entries
            : null;
      });
      answerOn('plugins.flutter.io/path_provider', (_) => dir.path);
    });

    Future<void> open(WidgetTester tester) async {
      await tester.pumpWidget(
        DocumentViewerApp(
          recent: FakeRecentFiles(),
          incoming: FakeIncomingFiles(),
          folders: FakeFolderStore(),
          pickFile: () async =>
              LocalFile(name: 'files.7z', path: '/files.7z', size: 1),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Open file'));
      await tester.pumpAndSettle();
    }

    const refusal = 'RAR and 7Z with a password do not open on the iPhone yet';

    testWidgets('no password is asked when it would not help', (tester) async {
      entries = [entry('a.txt', isProtected: true)];
      await open(tester);
      await tester.tap(find.text('a.txt'));
      await tester.pumpAndSettle();
      expect(find.text(refusal), findsOneWidget);
      await tester.tap(find.byTooltip('Unpack all'));
      await tester.pumpAndSettle();
      expect(calls.map((call) => call.method), ['list']);
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

    testWidgets('protected names are explained', (tester) async {
      instead = (_) => throw PlatformException(code: 'protected');
      await open(tester);
      expect(find.text(refusal), findsOneWidget);
      expect(find.text('A ZIP with a password opens.'), findsOneWidget);
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

    testWidgets('all goes to the folder of the app', (tester) async {
      entries = [entry('a.txt')];
      await open(tester);
      await tester.runAsync(() async {
        await tester.tap(find.byTooltip('Unpack all'));
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pumpAndSettle();
      expect((calls.last.arguments as Map)['folder'], '${dir.path}/files');
      expect(find.textContaining('Doc Viewer/files'), findsOneWidget);
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
  });
}
