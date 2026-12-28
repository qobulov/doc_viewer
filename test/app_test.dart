import 'package:doc_viewer/app/app.dart';
import 'package:doc_viewer/features/file_manager/local_file.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_folder_store.dart';
import 'fake_incoming_files.dart';
import 'fake_recent_files.dart';

LocalFile file(String name, {String path = '/none', int size = 2048}) =>
    LocalFile(name: name, path: path, size: size);

Future<void> openFile(WidgetTester tester) async {
  await tester.pumpAndSettle();
  await tester.tap(find.text('Open file'));
  await tester.pumpAndSettle();
}

Future<void> goBack(WidgetTester tester) async {
  await tester.pageBack();
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    final view = TestWidgetsFlutterBinding.ensureInitialized()
        .platformDispatcher
        .views
        .first;
    view.physicalSize = const Size(1080, 2800);
    addTearDown(view.resetPhysicalSize);
  });

  test('category comes from the extension, in any letter case', () {
    expect(file('A.PDF').category, FileCategory.pdf);
    expect(file('photo.v2.JPeG').category, FileCategory.images);
    expect(file('notes.md').category, FileCategory.text);
    expect(file('plan.pptx').category, FileCategory.office);
    expect(file('README').category, FileCategory.other);
    for (final name in [
      'docker-compose.yml', 'Dockerfile', 'Dockerfile.dev', 'api.Dockerfile', //
      '.env', '.env.local', '.gitignore', '.eslintrc', 'Makefile', 'main.go',
      'go.mod', 'values.yaml', 'App.tsx', 'query.sql', 'pubspec.lock',
    ]) {
      expect(file(name).category, FileCategory.code, reason: name);
    }
    expect(file('.hidden.pdf').category, FileCategory.pdf);
    expect(file('.gitignore').extension, '');
  });

  testWidgets('a file of an unknown type shows its size, not a recent file', (
    tester,
  ) async {
    await tester.pumpWidget(
      DocumentViewerApp(
        recent: FakeRecentFiles(),
        incoming: FakeIncomingFiles(),
        folders: FakeFolderStore(),
        pickFile: () async => file('plan.dwg'),
      ),
    );
    await openFile(tester);
    expect(find.text('DWG file'), findsOneWidget);
    await goBack(tester);
    expect(find.text('plan.dwg'), findsNothing);
  });

  testWidgets('recent files: filter, page, remove', (tester) async {
    await tester.pumpWidget(
      DocumentViewerApp(
        recent: FakeRecentFiles([
          file('book.pdf').copyWith(page: 12),
          file('notes.txt'),
          file('photo.png'),
          file('old.pdf').copyWith(page: 3),
        ]),
        incoming: FakeIncomingFiles(),
        folders: FakeFolderStore(),
        pickFile: () async => null,
      ),
    );
    await tester.pumpAndSettle();
    // Two cards fit on a phone, the rest is in the list.
    expect(find.text('Page 12'), findsOneWidget);
    expect(find.text('TXT · 2.0 KB'), findsOneWidget);
    expect(find.text('PDF · 2.0 KB · page 3'), findsOneWidget);
    expect(find.text('PDF · 2.0 KB · page 12'), findsNothing);
    await tester.tap(find.widgetWithText(FilterChip, 'PDF'));
    await tester.pumpAndSettle();
    expect(find.text('photo.png'), findsNothing);
    expect(find.text('PDF · 2.0 KB · page 12'), findsOneWidget);
    for (var count = 0; count < 2; count++) {
      await tester.tap(find.byTooltip('File options').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove from recent'));
      await tester.pumpAndSettle();
    }
    expect(find.text('No recent files in PDF'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilterChip, 'PDF'));
    await tester.pumpAndSettle();
    expect(find.text('photo.png'), findsOneWidget);
  });

  testWidgets('cancel does nothing, an error is shown', (tester) async {
    var fail = false;
    await tester.pumpWidget(
      DocumentViewerApp(
        recent: FakeRecentFiles(),
        incoming: FakeIncomingFiles(),
        folders: FakeFolderStore(),
        pickFile: () async => fail ? throw const FormatException('x') : null,
      ),
    );
    await openFile(tester);
    expect(find.text('Files you open appear here'), findsOneWidget);
    fail = true;
    await openFile(tester);
    expect(find.textContaining('Cannot open this file'), findsOneWidget);
  });

  testWidgets('fits a small phone with large text', (tester) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(
      DocumentViewerApp(
        recent: FakeRecentFiles([
          file('a long name of a book.pdf').copyWith(page: 12),
          file('notes.txt'),
          file('photo.png'),
        ]),
        incoming: FakeIncomingFiles(),
        folders: FakeFolderStore(),
        pickFile: () async => null,
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
