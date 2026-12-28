import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '../../l10n/l10n.dart';
import '../../shared/kept_values.dart';
import '../file_manager/file_icon.dart';
import '../file_manager/local_file.dart';
import '../viewer/viewer_message.dart';
import '../viewer/viewer_scaffold.dart';
import 'film_speed.dart';

/// Plays video and sound with what the device can decode.
class MediaViewer extends StatefulWidget {
  const MediaViewer({
    super.key,
    required this.file,
    this.correct = correctedFilm,
  });

  final LocalFile file;

  /// Gives a copy to play in place of a film with wrong times.
  final Future<File?> Function(String path) correct;

  @override
  State<MediaViewer> createState() => _MediaViewerState();
}

class _MediaViewerState extends State<MediaViewer> {
  /// Made by the time the film is ready.
  late VideoPlayerController _player;
  bool _hasPlayer = false;

  /// Deleted with the viewer.
  File? _corrected;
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

  Future<void> _makePlayer() async {
    if (widget.file.category == FileCategory.video) {
      _corrected = await widget.correct(widget.file.path);
    }
    if (!mounted) return _removeCorrected();
    _player = VideoPlayerController.file(_corrected ?? File(widget.file.path))
      ..addListener(_keepAwake)
      ..addListener(_keepPlace);
    _hasPlayer = true;
  }

  void _removeCorrected() {
    _corrected?.delete().ignore();
    _corrected = null;
  }

  void _tellCorrected() =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(context.l10n.speedCorrected)));

  Future<void> _start() async {
    try {
      await _makePlayer();
      if (!mounted) return;
      await _player.initialize();
      if (!mounted) return;
      setState(() => _isReady = true);
      if (_corrected != null) _tellCorrected();
      await _goBack();
      await _player.play();
    } catch (_) {
      if (mounted) setState(() => _hasFailed = true);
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
    _removeCorrected();
    super.dispose();
  }

  bool get _hasPicture => _player.value.size.shortestSide > 0;

  @override
  Widget build(BuildContext context) => ViewerScaffold(
    file: widget.file,
    actions: [
      if (_isReady && !_hasFailed && _hasPicture)
        IconButton(
          tooltip: context.l10n.turnFilm,
          onPressed: () => setState(() => _turns = (_turns + 3) % 4),
          icon: const Icon(Icons.rotate_90_degrees_ccw_rounded),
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
        ? const Center(child: CircularProgressIndicator())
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
                  child: Slider(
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
                  icon: const Icon(Icons.replay_10_rounded),
                ),
                const SizedBox(width: 12),
                IconButton.filled(
                  tooltip: value.isPlaying
                      ? context.l10n.pause
                      : context.l10n.play,
                  iconSize: 36,
                  onPressed: () => _playOrPause(value),
                  icon: Icon(
                    value.isPlaying
                        ? Icons.pause_rounded
                        : Icons.play_arrow_rounded,
                  ),
                ),
                const SizedBox(width: 12),
                IconButton(
                  tooltip: context.l10n.tenOn,
                  onPressed: () => player.seekTo(value.position + _step),
                  icon: const Icon(Icons.forward_10_rounded),
                ),
                SizedBox(
                  width: 64,
                  child: PopupMenuButton<double>(
                    tooltip: context.l10n.speed,
                    onSelected: player.setPlaybackSpeed,
                    itemBuilder: (_) => [
                      for (final speed in _speeds)
                        PopupMenuItem(value: speed, child: Text('$speed×')),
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
