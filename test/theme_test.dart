import 'dart:io';

import 'package:doc_viewer/app/theme.dart';
import 'package:doc_viewer/features/file_manager/file_icon.dart';
import 'package:doc_viewer/features/file_manager/local_file.dart';
import 'package:doc_viewer/features/viewer/bytes_viewer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final brightness in Brightness.values) {
    test('texts are readable: ${brightness.name}', () {
      final colors = appTheme(brightness).colorScheme;
      double contrast(Color a, Color b) {
        final [low, high] = [a.computeLuminance(), b.computeLuminance()]
          ..sort();
        return (high + 0.05) / (low + 0.05);
      }

      for (final (text, page) in [
        (colors.onSurface, colors.surface),
        (colors.onSurfaceVariant, colors.surfaceContainerHigh),
        (colors.primary, colors.surface),
        (colors.onPrimary, colors.primary),
        (colors.error, colors.surface),
      ]) {
        expect(contrast(text, page), greaterThan(4.5), reason: '$text $page');
      }
    });
  }

  testWidgets('there is an icon for every type', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: SingleChildScrollView(
          child: Wrap(
            children: [
              for (final category in FileCategory.values)
                for (final extension in {...category.extensions, 'zzz'})
                  FileIcon(name: 'a.$extension', size: 40),
            ],
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('an unknown file is shown as bytes', (tester) async {
    final folder = Directory.systemTemp.createTempSync();
    addTearDown(() => folder.deleteSync(recursive: true));
    final path = '${folder.path}/x';
    File(path).writeAsBytesSync([0, 255, ...'Salom'.codeUnits]);
    await tester.pumpWidget(
      MaterialApp(
        home: BytesViewer(
          file: LocalFile(name: 'plan.dwg', path: path, size: 7),
        ),
      ),
    );
    expect(find.text('DWG file'), findsOneWidget);
    expect(find.textContaining('00 FF 53 61 6C 6F 6D'), findsOneWidget);
    expect(find.textContaining('··Salom'), findsOneWidget);
  });
}
