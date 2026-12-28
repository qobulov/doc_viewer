import 'dart:io';

import 'package:doc_viewer/app/app.dart';
import 'package:doc_viewer/features/file_manager/local_file.dart';
import 'package:doc_viewer/features/file_manager/recent_files.dart';
import 'package:doc_viewer/features/pdf_markup/signature.dart';
import 'package:doc_viewer/features/settings/app_info.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_folder_store.dart';
import 'fake_incoming_files.dart';
import 'fake_recent_files.dart';

void main() {
  late FakeRecentFiles recent;
  late FakeFolderStore folders;

  Future<void> openSettings(WidgetTester tester) async {
    recent = FakeRecentFiles([
      LocalFile(name: 'a.pdf', path: '', size: 1024),
      LocalFile(name: 'b.zip', path: '', size: 1024),
    ]);
    folders = FakeFolderStore()..device = (folders: const [], canAsk: true);
    await tester.pumpWidget(
      DocumentViewerApp(
        recent: recent,
        incoming: FakeIncomingFiles(),
        folders: folders,
        pickFile: () async => null,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text).last);
    await tester.tap(find.text(text).last);
    await tester.pumpAndSettle();
  }

  testWidgets('the night theme', (tester) async {
    await openSettings(tester);
    Brightness shown() =>
        Theme.of(tester.element(find.byType(Scaffold).last)).brightness;
    expect(shown(), Brightness.light);
    await tap(tester, 'Theme');
    await tap(tester, 'Night');
    expect(shown(), Brightness.dark);
    expect(find.text('Night'), findsOneWidget);
  });

  testWidgets('the language, and back to the one of the device', (
    tester,
  ) async {
    await openSettings(tester);
    await tap(tester, 'Language');
    await tap(tester, 'Русский');
    expect(find.text('Настройки'), findsOneWidget);
    await tap(tester, 'Язык');
    await tap(tester, 'Как на устройстве');
    expect(find.text('Settings'), findsOneWidget);
  });

  testWidgets('recent files are cleared only after a yes', (tester) async {
    await openSettings(tester);
    expect(find.text('2 files · 2.0 KB'), findsOneWidget);
    await tap(tester, 'Clear recent files');
    await tap(tester, 'Cancel');
    expect(recent.files, hasLength(2));
    await tap(tester, 'Clear recent files');
    await tap(tester, 'Clear');
    expect(recent.files, isEmpty);
    expect(find.text('The list is empty'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('a.pdf'), findsNothing);
  });

  testWidgets('access to all files', (tester) async {
    await openSettings(tester);
    expect(find.text('Not allowed. Tap to allow.'), findsOneWidget);
    await tap(tester, 'Access to all files');
    expect(find.text('Allowed'), findsOneWidget);
  });

  test('clearing deletes the copies', () async {
    final home = await Directory.systemTemp.createTemp();
    addTearDown(() => home.delete(recursive: true));
    final source = File('${home.path}/x.txt')..writeAsStringSync('salom');
    final files = RecentFiles(parent: () async => home);
    final kept = await files.add(
      LocalFile(name: 'x.txt', path: source.path, size: 5),
    );
    expect(File(kept.path).existsSync(), isTrue);
    await files.clear();
    // The viewer still shows it.
    expect(File(kept.path).existsSync(), isTrue);
    await files.closed();
    expect(File(kept.path).existsSync(), isFalse);
    expect(await RecentFiles(parent: () async => home).all(), isEmpty);
  });

  test('the signature is deleted', () async {
    final home = await Directory.systemTemp.createTemp();
    addTearDown(() => home.delete(recursive: true));
    final store = SignatureStore(parent: () async => home);
    await store.delete();
    await store.save(
      Signature.fromDrawing([
        [Offset.zero, const Offset(9, 9)],
      ])!,
    );
    expect(await store.load(), isNotNull);
    await store.delete();
    expect(await store.load(), isNull);
  });

  test('the version is the one of the package', () {
    final package = File('pubspec.yaml').readAsStringSync();
    expect(package, contains('\nversion: $appVersion+'));
  });
}
