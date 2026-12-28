import 'dart:io';

import 'package:doc_viewer/app/app.dart';
import 'package:doc_viewer/features/look/look.dart';
import 'package:doc_viewer/features/look/splash.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_folder_store.dart';
import 'fake_incoming_files.dart';
import 'fake_recent_files.dart';

void main() {
  Occasion on(int month, int day, [int year = 2027]) =>
      occasionOn(DateTime(year, month, day, 23, 59));

  test('the look of each season', () {
    expect(on(2, 28), (look: Look.winter, holiday: null));
    expect(on(4, 1), (look: Look.spring, holiday: null));
    expect(on(7, 15), (look: Look.summer, holiday: null));
    expect(on(11, 30), (look: Look.autumn, holiday: null));
    expect(on(12, 1).look, Look.winter);
  });

  test('holidays with a fixed day', () {
    for (final (month, day, look) in [
      (12, 28, Look.newYear),
      (1, 1, Look.newYear),
      (3, 8, Look.women),
      (3, 21, Look.navruz),
      (9, 1, Look.independence),
      (12, 8, Look.independence),
      // These keep the look of the season and have only a greeting.
      (1, 14, Look.winter),
      (5, 9, Look.spring),
      (10, 1, Look.autumn),
    ]) {
      final occasion = on(month, day);
      expect(occasion.look, look, reason: '$day.$month');
      expect(occasion.holiday, isNotNull, reason: '$day.$month');
    }
    expect(on(1, 8).look, Look.winter);
    expect(on(9, 3).look, Look.autumn);
  });

  test('hayit moves through the years, one day more or less', () {
    for (final (year, month, day, holiday) in [
      (2024, 4, 10, Holiday.ramadan),
      (2025, 3, 31, Holiday.ramadan),
      (2025, 6, 7, Holiday.kurban),
      (2026, 3, 20, Holiday.ramadan),
      (2026, 5, 27, Holiday.kurban),
      (2027, 3, 10, Holiday.ramadan),
      (2027, 5, 17, Holiday.kurban),
    ]) {
      final first = on(month, day, year);
      expect(first.look, Look.hayit, reason: '$year-$month-$day');
      expect(first.holiday, holiday);
      expect(on(month, day - 1, year).look, isNot(Look.hayit));
    }
    expect(on(3, 12).look, Look.hayit);
    expect(on(3, 13).look, isNot(Look.hayit));
  });

  test('each look has its pictures, its icon and its colours', () {
    final python = File('design/logo/logo.py').readAsStringSync();
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    final kotlin = File(
      'android/app/src/main/kotlin/com/azizbek/doc_viewer/AppIcon.kt',
    ).readAsStringSync();
    final splash = File('android/app/src/main/res/values-v31/splash.xml')
        .readAsStringSync();
    String hex(Color color) =>
        '#${(color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';
    for (final look in Look.values) {
      final id = look.id;
      expect(File('assets/look/$id.webp').existsSync(), isTrue);
      expect(python, contains('("${hex(look.top)}", "${hex(look.bottom)}")'));
      expect(manifest, contains('".icon_$id"'));
      // Never the app itself: Android would close it when its icon changes.
      expect(
        manifest.split('".icon_$id"').last.split('</activity-alias>').first,
        contains('android:targetActivity=".LauncherActivity"'),
      );
      expect(kotlin, contains('"$id" to R.style.Splash_$id'));
      expect(
        splash,
        contains(
          'Splash_$id" parent="LaunchTheme">\n        '
          '<item name="android:windowSplashScreenBackground">'
          '${hex(look.middle)}<',
        ),
      );
    }
  });

  for (final (size, textScale) in [
    (const Size(320, 480), 1.3),
    (const Size(1280, 800), 1.3),
    (const Size(860, 411), 1.0),
  ]) {
    testWidgets('the splash names the author and goes away: $size', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final splash = await tester.runAsync(
        () => Splash.load(DateTime(2027, 10, 1)),
      );
      await tester.pumpWidget(
        DocumentViewerApp(
          splash: splash,
          recent: FakeRecentFiles(),
          incoming: FakeIncomingFiles(),
          folders: FakeFolderStore(),
          pickFile: () async => null,
        ),
      );
      await tester.pump(const Duration(milliseconds: 700));
      expect(find.textContaining('Azizbek Qobulov'), findsOneWidget);
      expect(find.textContaining('Teachers'), findsOneWidget);
      expect(
        tester.getCenter(find.byType(RawImage).last),
        size.center(Offset.zero),
      );
      final author = tester.getRect(find.textContaining('Azizbek Qobulov'));
      final greeting = tester.getRect(find.textContaining('Teachers'));
      expect(greeting.bottom, lessThanOrEqualTo(author.top));
      expect(author.bottom, lessThan(size.height));
      expect(tester.takeException(), isNull);

      await tester.tapAt(size.center(Offset.zero));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
      expect(find.byType(SplashView), findsNothing);
      expect(find.text('My Files').hitTestable(), findsOneWidget);
    });
  }
}
