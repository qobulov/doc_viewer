import 'dart:convert';
import 'dart:io';

import 'package:doc_viewer/features/file_manager/local_file.dart';
import 'package:doc_viewer/features/media/film_speed.dart';
import 'package:doc_viewer/features/media/film_weight.dart';
import 'package:doc_viewer/features/media/media_viewer.dart';
import 'package:doc_viewer/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

/// A film of [size]; sound alone has no size.
class FakePlayer extends VideoPlayerPlatform {
  FakePlayer(this.size, {this.refused = const {}});

  final Size size;

  /// Files too heavy for this device.
  final Set<String> refused;
  String? played;

  @override
  Future<void> init() async {}

  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async {
    played = Uri.parse(options.dataSource.uri!).toFilePath();
    return 1;
  }

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) => refused.contains(played)
      ? Stream.error(PlatformException(code: 'VideoError', message: 'Refused'))
      : Stream.value(
          VideoEvent(
            eventType: VideoEventType.initialized,
            duration: const Duration(seconds: 27),
            size: size,
          ),
        );

  @override
  Widget buildViewWithOptions(VideoViewOptions options) =>
      const SizedBox.expand(key: Key('film'));

  @override
  Future<Duration> getPosition(int playerId) async => Duration.zero;

  @override
  Future<void> setLooping(int playerId, bool looping) async {}
  @override
  Future<void> setVolume(int playerId, double volume) async {}
  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}
  @override
  Future<void> play(int playerId) async {}
  @override
  Future<void> pause(int playerId) async {}
  @override
  Future<void> dispose(int playerId) async {}
}

void main() {
  late Directory folder;
  setUpAll(() => folder = Directory.systemTemp.createTempSync('media'));
  tearDownAll(() => folder.deleteSync(recursive: true));

  Future<void> open(
    WidgetTester tester,
    Size film, {
    File? corrected,
    File? lighter,
    Set<String> refused = const {},
  }) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('doc_viewer/screen'),
      (_) async => null,
    );
    VideoPlayerPlatform.instance = FakePlayer(film, refused: refused);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: MediaViewer(
          file: LocalFile(name: 'film.mp4', path: '/film.mp4', size: 1),
          correct: (_) async => corrected,
          lighten: (_) async => lighter,
        ),
      ),
    );
    for (var i = 0; i < 20; i++) {
      await tester.pump();
    }
  }

  testWidgets('a film that lies on its side can be turned', (tester) async {
    await open(tester, const Size(2160, 3840));
    final film = find.byKey(const Key('film'));
    Size shown() => tester.getRect(film).size;
    expect(shown().aspectRatio, closeTo(9 / 16, 0.01));

    // What was on the right comes to the top.
    await tester.tap(find.byTooltip('Turn'));
    await tester.pump();
    expect(shown().aspectRatio, closeTo(16 / 9, 0.01));
    final box = tester.renderObject<RenderBox>(film);
    final right = box.localToGlobal(box.size.centerRight(Offset.zero));
    expect(right.dy, closeTo(tester.getRect(film).top, 0.1));

    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byTooltip('Turn'));
      await tester.pump();
    }
    expect(shown().aspectRatio, closeTo(9 / 16, 0.01));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a corrected film is played, and deleted after it', (
    tester,
  ) async {
    final film = File('${folder.path}/0.mp4')..writeAsStringSync('film');
    await open(tester, const Size(64, 112), corrected: film);
    final player = VideoPlayerPlatform.instance as FakePlayer;
    expect(player.played, film.path);
    expect(find.textContaining('right speed'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    expect(film.existsSync(), isFalse);
  });

  testWidgets('a film too heavy for the device is played in another version', (
    tester,
  ) async {
    const size = Size(64, 112);
    final corrected = File('${folder.path}/1.mp4');
    final lighter = File('${folder.path}/2.mp4');
    String? played() => (VideoPlayerPlatform.instance as FakePlayer).played;

    await open(tester, size, lighter: lighter);
    expect(played(), '/film.mp4');
    await tester.pumpWidget(const SizedBox());

    await open(tester, size, lighter: lighter, refused: {'/film.mp4'});
    expect(played(), lighter.path);
    expect(find.textContaining('fewer pictures'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());

    // Better at a wrong speed than not at all.
    final refused = {corrected.path};
    await open(tester, size, corrected: corrected, refused: refused);
    expect(played(), '/film.mp4');
    expect(find.byKey(const Key('film')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());

    await open(tester, size, refused: {'/film.mp4'});
    expect(find.text('Cannot play this file'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  test('pictures that no other needs are left out', () {
    for (final name in ['fast_avc', 'fast_hevc']) {
      final path = 'test/media/$name.mp4';
      final copy = '${folder.path}/$name.mp4';
      expect(lightenFilm(path, copy), isTrue, reason: name);
      // The old list of the pictures is all that no longer counts.
      final expected = File(path).readAsBytesSync();
      final list = latin1.decode(expected).indexOf('moov');
      expected.setAll(list, 'free'.codeUnits);
      final after = File(copy).readAsBytesSync();
      expect(after.sublist(0, expected.length), expected, reason: name);
      // It has about 30 a second now.
      expect(lightenFilm(copy, '${folder.path}/again.mp4'), isFalse);
    }
    expect(lightenFilm('test/media/right.mp4', '${folder.path}/r'), isFalse);
  });

  test('only the times of a film are changed', () {
    final copy = '${folder.path}/copy.mp4';
    const path = 'test/media/slow.mp4';
    final before = File(path).readAsBytesSync();
    expect(correctFilm(path, copy), isTrue);
    expect(File(path).readAsBytesSync(), before);
    final after = File(copy).readAsBytesSync();
    expect(after.length, before.length);
    final media = latin1.decode(before).indexOf('mdat');
    expect(after.sublist(media), before.sublist(media));
    // Nothing is left to correct.
    expect(correctFilm(copy, '${folder.path}/again.mp4'), isFalse);
  });

  test('also with sound that has a start of its own length', () {
    final copy = '${folder.path}/copy_he.mp4';
    expect(correctFilm('test/media/slow_he.mp4', copy), isTrue);
    expect(correctFilm(copy, '${folder.path}/again.mp4'), isFalse);
  });

  test('right films stay as they are, also with halved sound parts', () {
    for (final name in ['right', 'he']) {
      final copy = '${folder.path}/$name.mp4';
      expect(correctFilm('test/media/$name.mp4', copy), isFalse);
      expect(File(copy).existsSync(), isFalse);
    }
  });

  test('a damaged film is left to the player', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => folder.path,
        );
    final bytes = File('test/media/slow.mp4').readAsBytesSync();
    final path = '${folder.path}/cut.mp4';
    // Cut before the list of the times ends.
    final listed = latin1.decode(bytes).indexOf('mdat') - 8;
    for (var length = 0; length < listed; length += 197) {
      File(path).writeAsBytesSync(bytes.sublist(0, length));
      expect(await correctedFilm(path), isNull);
    }
    File(path).writeAsBytesSync(bytes);
    final corrected = await correctedFilm(path);
    expect(
      corrected!.path,
      '${folder.path}/films/${corrected.path.split('/').last}',
    );
  });

  testWidgets('sound has nothing to turn', (tester) async {
    await open(tester, Size.zero);
    expect(find.byTooltip('Pause'), findsOneWidget);
    expect(find.byTooltip('Turn'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
}
