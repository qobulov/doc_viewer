import 'dart:convert';
import 'dart:io';

import 'package:doc_viewer/app/app.dart';
import 'package:doc_viewer/app/language_setting.dart';
import 'package:doc_viewer/features/editing/save_dialogs.dart';
import 'package:doc_viewer/features/file_manager/local_file.dart';
import 'package:doc_viewer/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_folder_store.dart';
import 'fake_incoming_files.dart';
import 'fake_recent_files.dart';

Map<String, Object?> texts(String language) =>
    jsonDecode(File('lib/l10n/app_$language.arb').readAsStringSync());

void main() {
  test('each language has all texts, with the same places to fill', () {
    final english = texts('en');
    final keys = {...english.keys.where((key) => !key.startsWith('@'))};
    for (final language in ['uz', 'ru']) {
      final others = texts(language);
      expect({...others.keys.where((key) => !key.startsWith('@'))}, keys);
      for (final key in keys) {
        final text = others[key]! as String;
        expect(text.trim(), isNotEmpty, reason: '$language $key');
        final details = english['@$key'] as Map<String, Object?>?;
        final places = details?['placeholders'] as Map<String, Object?>?;
        for (final place in places?.keys ?? const <String>[]) {
          expect(text, contains('{$place'), reason: '$language $key');
        }
      }
    }
  });

  test('no text of a widget is written in the code', () {
    final written = RegExp(
      r"(Text\(|tooltip: |title: |detail: |hintText: |semanticsLabel: |"
      r"semanticLabel: |showMessage\()\s*'[A-Z][a-z]",
      caseSensitive: true,
    );
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      final code = file
          .readAsStringSync()
          // The name of the app is the same in each language.
          .replaceAll("'Doc Viewer'", '');
      expect(written.firstMatch(code)?.group(0), isNull, reason: file.path);
    }
  });

  test('Russian numbers', () {
    final l10n = lookupAppLocalizations(const Locale('ru'));
    expect([1, 3, 11, 21, 25].map(l10n.fileCount), [
      '1 файл',
      '3 файла',
      '11 файлов',
      '21 файл',
      '25 файлов',
    ]);
    expect(l10n.deleteItems(2), 'Удалить 2 элемента?');
  });

  // The font of the tests is twice as wide as a real one.
  setUpAll(() async {
    final font = File('assets/fonts/LiberationSans-Regular.ttf');
    final loader = FontLoader('Roboto')
      ..addFont(font.readAsBytes().then(ByteData.sublistView));
    await loader.load();
  });

  Widget app(LanguageSetting language, FakeFolderStore folders) =>
      DocumentViewerApp(
        language: language,
        recent: FakeRecentFiles([
          LocalFile(name: 'kitob.epub', path: '', size: 2048, page: 3),
          LocalFile(name: 'rasm.png', path: '', size: 2048),
        ]),
        incoming: FakeIncomingFiles(),
        folders: folders,
        pickFile: () async => null,
      );

  for (final code in ['en', 'uz', 'ru']) {
    for (final size in [const Size(360, 740), const Size(1200, 750)]) {
      testWidgets('all fits on $size in $code', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final l10n = lookupAppLocalizations(Locale(code));
        final folders = FakeFolderStore([entry('a.pdf'), entry('b.txt')])
          ..device = (folders: const [], canAsk: true);
        final language = LanguageSetting()..value = Locale(code);
        await tester.pumpWidget(app(language, folders));
        await tester.pumpAndSettle();
        expect(find.text(l10n.myFiles), findsOneWidget);
        expect(find.text(l10n.showAllFiles), findsOneWidget);
        expect(find.textContaining(l10n.chapterNumber(3)), findsWidgets);

        await tester.tap(find.byTooltip(l10n.settings));
        await tester.pumpAndSettle();
        expect(find.text(l10n.accessIsOff), findsOneWidget);
        await tester.tap(find.text(l10n.language));
        await tester.pumpAndSettle();
        expect(find.text('Русский'), findsWidgets);
        await tester.tapAt(Offset.zero);
        await tester.pumpAndSettle();
        await tester.tap(find.text(l10n.clearRecent));
        await tester.pumpAndSettle();
        expect(find.text(l10n.clearRecentDetail), findsOneWidget);
        await tester.tap(find.text(l10n.cancel));
        await tester.pumpAndSettle();
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.text('Books').first,
          100,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(find.text('Books').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Books').first);
        await tester.pumpAndSettle();
        await tester.longPress(find.text('a.pdf'));
        await tester.pumpAndSettle();
        expect(find.byTooltip(l10n.selectAll), findsOneWidget);
        await tester.tap(find.byTooltip(l10n.delete));
        await tester.pumpAndSettle();
        expect(find.text(l10n.deleteNamed('a.pdf')), findsOneWidget);
        await tester.tap(find.text(l10n.cancel));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip(l10n.copy));
        await tester.pumpAndSettle();
        expect(find.text(l10n.pasteHere), findsOneWidget);

        final context = tester.element(find.text(l10n.pasteHere));
        final choice = askWhereToSave(context, canReplace: true);
        await tester.pumpAndSettle();
        expect(find.text(l10n.replaceOriginalDetail), findsOneWidget);
        await tester.tap(find.text(l10n.shareCopy));
        await tester.pumpAndSettle();
        expect(await choice, SaveChoice.share);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('follows the device until a language is chosen', (tester) async {
    tester.platformDispatcher.localesTestValue = const [
      Locale('kk'),
      Locale('ru', 'UZ'),
    ];
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(app(LanguageSetting(), FakeFolderStore()));
    await tester.pumpAndSettle();
    expect(find.text('Мои файлы'), findsOneWidget);

    await tester.tap(find.byTooltip('Настройки'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Язык'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Oʻzbekcha'));
    await tester.pumpAndSettle();
    expect(find.text('Sozlamalar'), findsOneWidget);

    await tester.tap(find.text('Til'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Qurilmadagidek').last);
    await tester.pumpAndSettle();
    expect(find.text('Настройки'), findsOneWidget);
  });

  test('the choice is kept', () async {
    final folder = await Directory.systemTemp.createTemp();
    addTearDown(() => folder.delete(recursive: true));
    await LanguageSetting(directory: () async => folder)
        .choose(const Locale('uz'));
    expect(File('${folder.path}/language').readAsStringSync(), 'uz');
  });
}
