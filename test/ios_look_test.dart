import 'package:doc_viewer/app/app.dart';
import 'package:doc_viewer/app/theme_setting.dart';
import 'package:doc_viewer/features/editing/save_dialogs.dart';
import 'package:doc_viewer/features/file_manager/local_file.dart';
import 'package:doc_viewer/l10n/l10n.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_folder_store.dart';
import 'fake_incoming_files.dart';
import 'fake_recent_files.dart';

final _onIos = TargetPlatformVariant.only(TargetPlatform.iOS);

void main() {
  late FakeFolderStore folders;
  late FakeRecentFiles recent;
  late ThemeSetting theme;

  Future<void> open(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(430, 932);
    addTearDown(tester.view.reset);
    folders = FakeFolderStore([entry('a.txt'), entry('b.txt', size: 2)]);
    recent = FakeRecentFiles([
      LocalFile(name: 'film.zip', path: '', size: 1024),
    ]);
    theme = ThemeSetting();
    await tester.pumpWidget(
      DocumentViewerApp(
        theme: theme,
        recent: recent,
        incoming: FakeIncomingFiles(),
        folders: folders,
        pickFile: () async => null,
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('home has a large title and menus of iOS', (tester) async {
    await open(tester);
    expect(find.byType(CupertinoSliverNavigationBar), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsNothing);
    await tap(tester, find.byTooltip('File options'));
    expect(find.byType(CupertinoMenuItem), findsNWidgets(4));
    await tap(tester, find.text('Remove from recent'));
    expect(recent.files, isEmpty);
    expect(find.byType(CupertinoMenuItem), findsNothing);
    // Nothing is left to open, so the button is large.
    expect(find.widgetWithText(FilledButton, 'Open file'), findsOneWidget);
  }, variant: _onIos);

  testWidgets('settings are chosen in a menu', (tester) async {
    await open(tester);
    await tap(tester, find.byTooltip('Settings'));
    await tap(tester, find.text('Theme'));
    await tap(tester, find.text('Night'));
    expect(theme.value, ThemeMode.dark);
    await tap(tester, find.text('Clear recent files'));
    expect(find.byType(CupertinoAlertDialog), findsOneWidget);
    await tap(tester, find.text('Clear'));
    expect(recent.files, isEmpty);
  }, variant: _onIos);

  testWidgets('files are changed with the bar at the bottom', (tester) async {
    await open(tester);
    await tap(tester, find.text('Books'));
    await tester.longPress(find.text('a.txt'));
    await tester.pumpAndSettle();
    expect(tester.getCenter(find.byTooltip('Delete')).dy, greaterThan(800));

    await tap(tester, find.byTooltip('More'));
    await tap(tester, find.text('Rename'));
    expect(find.byType(CupertinoTextField), findsOneWidget);
    await tester.enterText(find.byType(CupertinoTextField), 'b.txt');
    await tap(tester, find.widgetWithText(CupertinoDialogAction, 'Rename'));
    // The name is taken: the question stays, with the reason.
    expect(find.byType(CupertinoAlertDialog), findsOneWidget);
    await tester.enterText(find.byType(CupertinoTextField), 'c.txt');
    await tap(tester, find.widgetWithText(CupertinoDialogAction, 'Rename'));
    expect(find.text('c.txt'), findsOneWidget);

    await tester.longPress(find.text('c.txt'));
    await tester.pumpAndSettle();
    await tap(tester, find.byTooltip('Delete'));
    await tap(tester, find.widgetWithText(CupertinoDialogAction, 'Cancel'));
    expect(find.text('c.txt'), findsOneWidget);
    await tap(tester, find.byTooltip('Delete'));
    await tap(tester, find.widgetWithText(CupertinoDialogAction, 'Delete'));
    expect(find.text('c.txt'), findsNothing);
  }, variant: _onIos);

  testWidgets('a folder is sorted and searched', (tester) async {
    await open(tester);
    await tap(tester, find.text('Books'));
    double top(String name) => tester.getTopLeft(find.text(name)).dy;
    expect(top('a.txt'), lessThan(top('b.txt')));
    await tap(tester, find.byTooltip('More'));
    await tap(tester, find.text('Name'));
    expect(top('a.txt'), greaterThan(top('b.txt')));
    await tap(tester, find.byTooltip('Search'));
    await tester.enterText(find.byType(CupertinoSearchTextField), 'b');
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('a.txt'), findsNothing);
    await tap(tester, find.text('Cancel'));
    expect(find.text('a.txt'), findsOneWidget);
  }, variant: _onIos);

  testWidgets('a copy is saved from a sheet of iOS', (tester) async {
    SaveChoice? choice;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async =>
                choice = await askWhereToSave(context, canReplace: true),
            child: const Text('go'),
          ),
        ),
      ),
    );
    await tap(tester, find.text('go'));
    expect(find.byType(CupertinoActionSheetAction), findsNWidgets(4));
    await tap(tester, find.text('Replace the original'));
    expect(choice, SaveChoice.replace);
  }, variant: _onIos);
}
