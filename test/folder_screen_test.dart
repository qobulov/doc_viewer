import 'dart:async';

import 'package:doc_viewer/app/app.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_folder_store.dart';
import 'fake_incoming_files.dart';
import 'fake_recent_files.dart';

Future<void> tap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> select(WidgetTester tester, String name) async {
  await tester.longPress(find.text(name));
  await tester.pumpAndSettle();
}

Future<void> openBooks(WidgetTester tester, FakeFolderStore store) async {
  await tester.pumpWidget(
    DocumentViewerApp(
      recent: FakeRecentFiles(),
      incoming: FakeIncomingFiles(),
      pickFile: () async => null,
      folders: store,
    ),
  );
  await tester.pumpAndSettle();
  await tap(tester, find.text('Books'));
}

void main() {
  testWidgets('adds a folder and removes it from the list', (tester) async {
    final store = FakeFolderStore()..saved.clear();
    await tester.pumpWidget(
      DocumentViewerApp(
        recent: FakeRecentFiles(),
        incoming: FakeIncomingFiles(),
        pickFile: () async => null,
        folders: store,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Choose a folder'), findsOneWidget);
    await tap(tester, find.text('Add folder'));
    expect(find.text('Photos'), findsOneWidget);
    await tap(tester, find.byTooltip('Folder options'));
    await tap(tester, find.text('Remove from this list'));
    expect(find.text('Photos'), findsNothing);
  });

  testWidgets('all files: asks once, then shows the storage', (tester) async {
    final store = FakeFolderStore([entry('compose.yaml')])
      ..device = (folders: const [], canAsk: true);
    await tester.pumpWidget(
      DocumentViewerApp(
        recent: FakeRecentFiles(),
        incoming: FakeIncomingFiles(),
        pickFile: () async => null,
        folders: store,
      ),
    );
    await tester.pumpAndSettle();
    await tap(tester, find.text('Show all files on this device'));
    // Back from the settings.
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
    expect(find.text('Show all files on this device'), findsNothing);
    await tap(tester, find.text('Tablet'));
    expect(find.text('compose.yaml'), findsOneWidget);
  });

  testWidgets('list and grid show the same files', (tester) async {
    await openBooks(tester, FakeFolderStore([entry('a.docx', size: 2048)]));
    expect(find.text('2.0 KB'), findsOneWidget);
    await tap(tester, find.byTooltip('Show as grid'));
    expect(find.text('a.docx'), findsOneWidget);
    expect(find.text('2.0 KB'), findsNothing);
  });

  testWidgets('search shows only matching files, back closes it', (
    tester,
  ) async {
    await openBooks(tester, FakeFolderStore([entry('a.pdf'), entry('B.txt')]));
    await tap(tester, find.byTooltip('Search'));
    await tester.enterText(find.byType(TextField), 'b.');
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    expect(find.text('a.pdf'), findsNothing);
    expect(find.text('B.txt'), findsOneWidget);
    await select(tester, 'B.txt');
    await tap(tester, find.byTooltip('Clear selection'));
    expect(find.text('b.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    expect(find.text('Nothing found'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('a.pdf'), findsOneWidget);
  });

  testWidgets('delete asks first, and reports what could not be deleted', (
    tester,
  ) async {
    final store = FakeFolderStore([entry('a.txt'), entry('b.txt')])
      ..locked.add('b.txt');
    await openBooks(tester, store);
    await select(tester, 'a.txt');
    await tap(tester, find.byTooltip('Select all'));
    expect(find.text('2'), findsOneWidget);
    await tap(tester, find.byTooltip('Delete'));
    expect(find.text('Delete 2 items?'), findsOneWidget);
    await tap(tester, find.text('Cancel'));
    expect(store.files, hasLength(2));
    await tap(tester, find.byTooltip('Delete'));
    await tap(tester, find.widgetWithText(FilledButton, 'Delete'));
    expect(store.files.single.name, 'b.txt');
    expect(find.text('Deleting failed: b.txt'), findsOneWidget);
  });

  testWidgets('rename refuses a used name', (tester) async {
    final store = FakeFolderStore([entry('a.txt'), entry('b.txt')]);
    await openBooks(tester, store);
    await select(tester, 'a.txt');
    await tap(tester, find.byTooltip('More'));
    await tap(tester, find.text('Rename'));
    await tester.enterText(find.byType(TextField), 'B.txt');
    await tap(tester, find.widgetWithText(FilledButton, 'Rename'));
    expect(find.text('This name is already used here'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'c.txt');
    await tap(tester, find.widgetWithText(FilledButton, 'Rename'));
    expect(find.text('c.txt'), findsOneWidget);
    expect(find.text('a.txt'), findsNothing);
  });

  testWidgets('copies the selection into the open folder once', (tester) async {
    final store = FakeFolderStore([entry('a.txt')]);
    await openBooks(tester, store);
    await select(tester, 'a.txt');
    await tap(tester, find.byTooltip('Copy'));
    expect(find.text('1 item'), findsOneWidget);
    await tap(tester, find.text('Paste here'));
    expect(store.copied, ['a.txt -> Books']);
    expect(find.text('Paste here'), findsNothing);
  });

  testWidgets('moves the selection, but not into its own folder', (
    tester,
  ) async {
    final store = FakeFolderStore([entry('a.txt'), entry('b.txt')]);
    await openBooks(tester, store);
    await select(tester, 'a.txt');
    await tap(tester, find.byTooltip('Move'));
    expect(find.text('Move: 1 item'), findsOneWidget);
    // It is here already.
    await tap(tester, find.text('Paste here'));
    expect(store.copied, isEmpty);

    await select(tester, 'a.txt');
    await tap(tester, find.byTooltip('Move'));
    await tester.pageBack();
    await tester.pumpAndSettle();
    store.files
      ..clear()
      ..add(entry('c.txt'));
    await tap(tester, find.text('Books'));
    await tap(tester, find.text('Paste here'));
    expect(store.copied, ['a.txt => Books']);
  });

  testWidgets('makes a folder and refuses a used name', (tester) async {
    final store = FakeFolderStore([entry('a.txt')]);
    await openBooks(tester, store);
    await tap(tester, find.byTooltip('New folder'));
    await tester.enterText(find.byType(TextField), 'A.txt');
    await tap(tester, find.widgetWithText(FilledButton, 'Create'));
    expect(find.text('This name is already used here'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Yangi');
    await tap(tester, find.widgetWithText(FilledButton, 'Create'));
    expect(find.text('Yangi'), findsOneWidget);
  });

  testWidgets('a copy goes on outside the folder and tells its failure', (
    tester,
  ) async {
    final hold = Completer<void>();
    final store = FakeFolderStore([entry('a.txt')])
      ..locked.add('a.txt')
      ..holding = hold;
    await openBooks(tester, store);
    await select(tester, 'a.txt');
    await tap(tester, find.byTooltip('Copy'));
    await tester.tap(find.text('Paste here'));
    await tester.pump();
    expect(find.text('Copying 1 of 1'), findsOneWidget);
    await tester.pageBack();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    hold.complete();
    await tester.pumpAndSettle();
    expect(find.text('Copying failed: a.txt'), findsOneWidget);
  });

  testWidgets('a long copy can be stopped', (tester) async {
    final hold = Completer<void>();
    final store = FakeFolderStore([entry('a.txt'), entry('b.txt')])
      ..holding = hold;
    await openBooks(tester, store);
    await select(tester, 'a.txt');
    await tap(tester, find.byTooltip('Select all'));
    await tap(tester, find.byTooltip('Copy'));
    await tester.tap(find.text('Paste here'));
    await tester.pump();
    await tester.tap(find.text('Cancel'));
    hold.complete();
    await tester.pumpAndSettle();
    expect(store.copied, isEmpty);
    expect(find.textContaining('Copying'), findsNothing);
  });

  testWidgets('the folder is read again when the user comes back', (
    tester,
  ) async {
    final store = FakeFolderStore([entry('a.txt')]);
    await openBooks(tester, store);
    store.files.add(entry('downloaded.pdf'));
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
    expect(find.text('downloaded.pdf'), findsOneWidget);
  });

  testWidgets('back clears the selection before leaving', (tester) async {
    await openBooks(tester, FakeFolderStore([entry('a.txt')]));
    await select(tester, 'a.txt');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byTooltip('Clear selection'), findsNothing);
    expect(find.text('a.txt'), findsOneWidget);
  });

  testWidgets('a folder that is gone shows a message', (tester) async {
    await openBooks(tester, FakeFolderStore()..unreadable = true);
    expect(find.text('Cannot read this folder'), findsOneWidget);
  });
}
