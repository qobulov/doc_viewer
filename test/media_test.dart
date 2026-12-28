import 'package:doc_viewer/features/file_manager/local_file.dart';
import 'package:doc_viewer/features/media/media_viewer.dart';
import 'package:doc_viewer/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

/// A film of [size]; sound alone has no size.
class FakePlayer extends VideoPlayerPlatform {
  FakePlayer(this.size);

  final Size size;

  @override
  Future<void> init() async {}

  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async => 1;

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) => Stream.value(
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
  Future<void> open(WidgetTester tester, Size film) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('doc_viewer/screen'),
      (_) async => null,
    );
    VideoPlayerPlatform.instance = FakePlayer(film);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: MediaViewer(
          file: LocalFile(name: 'film.mp4', path: '/film.mp4', size: 1),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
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

  testWidgets('sound has nothing to turn', (tester) async {
    await open(tester, Size.zero);
    expect(find.byTooltip('Pause'), findsOneWidget);
    expect(find.byTooltip('Turn'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
}
