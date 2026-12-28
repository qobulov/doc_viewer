import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '../../l10n/l10n.dart';
import '../../shared/adaptive.dart';
import '../../shared/app_icons.dart';
import '../../shared/kept_values.dart';
import '../file_manager/file_icon.dart';
import '../file_manager/local_file.dart';
import '../viewer/viewer_message.dart';
import '../viewer/viewer_scaffold.dart';
import 'film_speed.dart';
import 'film_weight.dart';

/// Plays video and sound with what the device can decode.
class MediaViewer extends StatefulWidget {
  const MediaViewer({
    super.key,
    required this.file,
    this.correct = correctedFilm,
    this.lighten = lighterFilm,
  });

  final LocalFile file;

  /// Gives a copy to play in place of a film with wrong times.
  final Future<File?> Function(String path) correct;

  /// Gives a copy with fewer pictures, for a device that refuses the film.
  final Future<File?> Function(String path) lighten;

  @override
  State<MediaViewer> createState() => _MediaViewerState();
}

class _MediaViewerState extends State<MediaViewer> {
  /// Made by the time the film is ready.
  late VideoPlayerController _player;
  bool _hasPlayer = false;

  /// Deleted with the viewer.
  final _copies = <File>[];
  static const _screen = MethodChannel('doc_viewer/screen');

  bool _isReady = false;
  bool _hasFailed = false;
  bool _isAwake = false;

  /// Quarters of a circle, clockwise. Some films lie on their side.
  int _turns = 0;

  /// The screen stays on while a film plays, not while music does.
  void _keepAwake() => _setAwake(_player.value.isPlaying && _hasPicture);

  void _setAwake(bool isAwake) {
    if (isAwake == _isAwake) return;
    _isAwake = isAwake;
    unawaited(_screen.invokeMethod<void>('keepOn', isAwake));
  }

  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  /// What to play, best first: the next one is for a device that refuses those
  /// before it.
  Stream<({File file, String? note})> _versions() async* {
    final file = File(widget.file.path);
    if (widget.file.category != FileCategory.video) {
      yield (file: file, note: null);
      return;
    }
    final (:speedCorrected, :filmLightened) = _notes;
    final corrected = await _copy(widget.correct, file);
    final film = corrected ?? file;
    yield (file: film, note: corrected == null ? null : speedCorrected);
    final lighter = await _copy(widget.lighten, film);
    if (lighter != null) yield (file: lighter, note: filmLightened);
    if (corrected != null) yield (file: file, note: null);
  }

  late final _notes = (
    speedCorrected: context.l10n.speedCorrected,
    filmLightened: context.l10n.filmLightened,
  );

  Future<File?> _copy(
    Future<File?> Function(String path) make,
    File film,
  ) async {
    final copy = await make(film.path);
    if (copy != null) _copies.add(copy);
    return copy;
  }

  void _removeCopies() {
    for (final copy in _copies) {
      copy.delete().ignore();
    }
    _copies.clear();
  }

  Future<void> _start() async {
    try {
      await for (final (:file, :note) in _versions()) {
        if (!mounted) return _removeCopies();
        if (!await _canPlay(file)) continue;
        if (!mounted) return;
        setState(() => _isReady = true);
        if (note != null) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(note)));
        }
        await _goBack();
        return await _player.play();
      }
    } catch (_) {
      // Told below, as when no version can be played.
    }
    if (!mounted) return _removeCopies();
    setState(() => _hasFailed = true);
  }

  Future<bool> _canPlay(File file) async {
    if (_hasPlayer) unawaited(_player.dispose());
    _player = VideoPlayerController.file(file)
      ..addListener(_keepAwake)
      ..addListener(_keepPlace);
    _hasPlayer = true;
    try {
      await _player.initialize();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Shorter ones begin at the start again.
  static const _long = Duration(minutes: 5);
  Duration _kept = Duration.zero;

  Future<void> _goBack() async {
    final seconds = KeptValues.instance.placeIn(widget.file);
    if (seconds == null || _player.value.duration < _long) return;
    await _player.seekTo(Duration(seconds: seconds.round()));
  }

  void _keepPlace() {
    final value = _player.value;
    if (!value.isInitialized || value.duration < _long) return;
    if ((value.position - _kept).abs() < const Duration(seconds: 5)) return;
    _kept = value.position;
    final isOver =
        value.duration - value.position < const Duration(seconds: 20);
    KeptValues.instance.setPlace(
      widget.file,
      isOver ? 0 : value.position.inSeconds.toDouble(),
    );
  }

  @override
  void dispose() {
    _setAwake(false);
    if (_hasPlayer) _player.dispose();
    _removeCopies();
    super.dispose();
  }

  bool get _hasPicture => _player.value.size.shortestSide > 0;

  @override
  Widget build(BuildContext context) => ViewerScaffold(
    file: widget.file,
    hasOwnBar: true,
    actions: [
      if (_isReady && !_hasFailed && _hasPicture)
        IconButton(
          tooltip: context.l10n.turnFilm,
          onPressed: () => setState(() => _turns = (_turns + 3) % 4),
          icon: Icon(AppIcons.turn),
        ),
    ],
    bottomBar: _isReady && !_hasFailed
        ? SafeArea(top: false, child: _Controls(_player))
        : null,
    body: _hasFailed
        ? ViewerMessage(
            title: context.l10n.cannotPlay,
            detail: context.l10n.cannotPlayDetail,
          )
        : !_isReady
        ? const Center(child: CircularProgressIndicator.adaptive())
        : _hasPicture
        ? ColoredBox(
            color: Colors.black,
            child: Center(
              child: RotatedBox(
                quarterTurns: _turns,
                child: AspectRatio(
                  aspectRatio: _player.value.aspectRatio,
                  child: VideoPlayer(_player),
                ),
              ),
            ),
          )
        : Center(child: FileIcon(name: widget.file.name, size: 160)),
  );
}

class _Controls extends StatelessWidget {
  const _Controls(this.player);

  static const _speeds = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0];
  static const _step = Duration(seconds: 10);

  final VideoPlayerController player;

  static String _time(Duration time) {
    String two(int value) => value.toString().padLeft(2, '0');
    final minutes = '${two(time.inMinutes % 60)}:${two(time.inSeconds % 60)}';
    return time.inHours == 0 ? minutes : '${time.inHours}:$minutes';
  }

  Future<void> _playOrPause(VideoPlayerValue value) async {
    if (value.isPlaying) return player.pause();
    if (value.position >= value.duration) await player.seekTo(Duration.zero);
    await player.play();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: player,
    builder: (context, value, _) {
      final length = value.duration.inMilliseconds.toDouble();
      final position = value.position.inMilliseconds.toDouble();
      return Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Text(_time(value.position)),
                Expanded(
                  child: Slider.adaptive(
                    max: length <= 0 ? 1 : length,
                    value: position.clamp(0, length <= 0 ? 1 : length),
                    label: _time(value.position),
                    onChanged: length <= 0
                        ? null
                        : (to) =>
                              player.seekTo(Duration(milliseconds: to.round())),
                  ),
                ),
                Text(_time(value.duration)),
              ],
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const SizedBox(width: 64),
                IconButton(
                  tooltip: context.l10n.tenBack,
                  onPressed: () => player.seekTo(value.position - _step),
                  icon: Icon(AppIcons.back10),
                ),
                const SizedBox(width: 12),
                IconButton.filled(
                  tooltip: value.isPlaying
                      ? context.l10n.pause
                      : context.l10n.play,
                  iconSize: 36,
                  onPressed: () => _playOrPause(value),
                  icon: Icon(
                    value.isPlaying ? AppIcons.pause : AppIcons.playArrow,
                  ),
                ),
                const SizedBox(width: 12),
                IconButton(
                  tooltip: context.l10n.tenOn,
                  onPressed: () => player.seekTo(value.position + _step),
                  icon: Icon(AppIcons.forward10),
                ),
                SizedBox(
                  width: 64,
                  child: AppMenu(
                    tooltip: context.l10n.speed,
                    actions: [
                      for (final speed in _speeds)
                        MenuAction(
                          '$speed×',
                          () => player.setPlaybackSpeed(speed),
                          isChecked: speed == value.playbackSpeed,
                        ),
                    ],
                    child: SizedBox(
                      height: 48,
                      child: Center(child: Text('${value.playbackSpeed}×')),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    },
  );
}
