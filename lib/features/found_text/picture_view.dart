import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../l10n/l10n.dart';
import '../../shared/share_files.dart';
import 'picture_reader.dart';
import 'picture_words.dart';

const _doubleTapScale = 3.0;

/// A picture that can be made larger, with text that can be selected on it.
class PictureView extends StatefulWidget {
  const PictureView({
    super.key,
    required this.reader,
    required this.picture,
    this.onLongPress,
  });

  final PictureReader reader;

  /// Fills the place it gets as [BoxFit.contain] does.
  final Widget picture;

  /// While the text is not shown.
  final VoidCallback? onLongPress;

  @override
  State<PictureView> createState() => _PictureViewState();
}

class _PictureViewState extends State<PictureView> {
  final _view = TransformationController();
  Offset _tapped = Offset.zero;

  /// The tools would be in the way while a finger is moving.
  bool _isMoving = false;

  /// The end of the selection that stays while the other one is dragged.
  int _fixed = 0;

  /// From the finger to the point the handle stands for.
  Offset _grip = Offset.zero;

  /// The point under the magnifier; null when no handle is dragged.
  Offset? _looked;

  PictureReader get _reader => widget.reader;

  @override
  void dispose() {
    _view.dispose();
    super.dispose();
  }

  void _toggleZoom() {
    if (!_view.value.isIdentity()) {
      _view.value = Matrix4.identity();
      return;
    }
    final shift = _tapped * (1 - _doubleTapScale);
    _view.value = Matrix4.identity()
      ..translateByDouble(shift.dx, shift.dy, 0, 1)
      ..scaleByDouble(_doubleTapScale, _doubleTapScale, 1, 1);
  }

  void _setMoving(bool isMoving) {
    if (mounted && isMoving != _isMoving) setState(() => _isMoving = isMoving);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _reader,
    builder: (context, _) {
      final words = _reader.words;
      return LayoutBuilder(
        builder: (context, constraints) => Stack(
          fit: StackFit.expand,
          children: [
            GestureDetector(
              // They would make each tap on a word wait.
              onDoubleTapDown: words != null
                  ? null
                  : (details) => _tapped = details.localPosition,
              onDoubleTap: words != null ? null : _toggleZoom,
              onLongPress: _reader.isOn ? null : widget.onLongPress,
              child: InteractiveViewer(
                transformationController: _view,
                maxScale: 8,
                onInteractionStart: (_) => _setMoving(true),
                onInteractionEnd: (_) => _setMoving(false),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    widget.picture,
                    if (words != null)
                      Center(
                        child: AspectRatio(
                          aspectRatio: words.picture.aspectRatio,
                          // Not painted again while the picture is moved.
                          child: RepaintBoundary(
                            child: _TextLayer(
                              words: words,
                              reader: _reader,
                              onMoving: _setMoving,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (words != null)
              if (_reader.selection case final selection?)
                ListenableBuilder(
                  listenable: _view,
                  builder: (context, _) => _tools(
                    context,
                    words,
                    words.linesOf(selection),
                    constraints.biggest,
                  ),
                ),
          ],
        ),
      );
    },
  );

  // --- The handles and the menu: as large as ever when the picture grows ---

  /// From a point of the page to the screen.
  Matrix4 _toScreen(PictureWords words, Size screen) {
    final shown = applyBoxFit(
      BoxFit.contain,
      words.picture,
      screen,
    ).destination;
    final corner = Alignment.center
        .inscribe(shown, Offset.zero & screen)
        .topLeft;
    final scale = shown.width / words.picture.width;
    return _view.value.clone()
      ..translateByDouble(corner.dx, corner.dy, 0, 1)
      ..scaleByDouble(scale, scale, 1, 1)
      ..multiply(words.toPicture);
  }

  Widget _tools(
    BuildContext context,
    PictureWords words,
    List<Rect> lines,
    Size screen,
  ) {
    final toScreen = _toScreen(words, screen);
    Offset place(Offset point) => MatrixUtils.transformPoint(toScreen, point);
    final area = lines
        .map((line) => MatrixUtils.transformRect(toScreen, line))
        .reduce((all, line) => all.expandToInclude(line));
    return Stack(
      fit: StackFit.expand,
      children: [
        _handle(
          words,
          TextSelectionHandleType.left,
          place(lines.first.bottomLeft),
          screen,
        ),
        _handle(
          words,
          TextSelectionHandleType.right,
          place(lines.last.bottomRight),
          screen,
        ),
        if (_looked case final looked?)
          _Magnifier(point: looked, screen: screen),
        if (!_isMoving) _menu(context, area, screen),
      ],
    );
  }

  Widget _handle(
    PictureWords words,
    TextSelectionHandleType type,
    Offset point,
    Size screen,
  ) {
    const touch = 14.0;
    final controls = materialTextSelectionControls;
    final corner = point - controls.getHandleAnchor(type, 0);
    return Positioned(
      left: corner.dx - touch,
      top: corner.dy - touch,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanStart: (details) {
          final selection = _reader.selection!;
          _fixed = type == TextSelectionHandleType.left
              ? selection.last
              : selection.first;
          _grip = point - _onScreen(details.globalPosition);
          _setMoving(true);
        },
        onPanUpdate: (details) {
          // A little higher: the handle hangs under its line.
          final target =
              _onScreen(details.globalPosition) + _grip - const Offset(0, 6);
          setState(() => _looked = target);
          _reader.select(
            _fixed,
            words.endAt(_inPicture(target, words, screen), fixed: _fixed),
          );
        },
        onPanEnd: (_) => _release(),
        onPanCancel: _release,
        child: Padding(
          padding: const EdgeInsets.all(touch),
          child: controls.buildHandle(context, type, 0),
        ),
      ),
    );
  }

  void _release() {
    _looked = null;
    _setMoving(false);
  }

  Offset _onScreen(Offset global) =>
      (context.findRenderObject()! as RenderBox).globalToLocal(global);

  Offset _inPicture(Offset point, PictureWords words, Size screen) {
    final toPicture = Matrix4.inverted(_toScreen(words, screen));
    return MatrixUtils.transformPoint(
      words.toPicture,
      MatrixUtils.transformPoint(toPicture, point),
    );
  }

  Widget _menu(BuildContext context, Rect area, Size screen) {
    // Stays on the screen when the selection is larger than it.
    double inside(double y) => y.clamp(64, max(64, screen.height - 72));
    final middle = area.center.dx.clamp(0.0, screen.width);
    return AdaptiveTextSelectionToolbar.buttonItems(
      anchors: TextSelectionToolbarAnchors(
        primaryAnchor: Offset(middle, inside(area.top - 4)),
        secondaryAnchor: Offset(middle, inside(area.bottom + 28)),
      ),
      buttonItems: [
        ContextMenuButtonItem(label: context.l10n.copy, onPressed: _copy),
        ContextMenuButtonItem(label: context.l10n.share, onPressed: _share),
        ContextMenuButtonItem(
          label: context.l10n.selectAll,
          onPressed: _reader.selectAll,
        ),
      ],
    );
  }

  Future<void> _copy() => _use(
    (text) => Clipboard.setData(ClipboardData(text: text)),
    done: (l10n) => l10n.textCopied,
    failed: (l10n) => l10n.notDone,
  );

  Future<void> _share() =>
      _use(shareText, failed: (l10n) => l10n.cannotShareFile);

  Future<void> _use(
    Future<void> Function(String text) action, {
    Localized? done,
    required Localized failed,
  }) async {
    Localized? message = done;
    try {
      await action(_reader.selectedText);
      _reader.clear();
    } catch (_) {
      message = failed;
    }
    if (!mounted || message == null) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message(context.l10n))));
  }
}

/// Shows what the finger covers while a handle is dragged.
class _Magnifier extends StatelessWidget {
  const _Magnifier({required this.point, required this.screen});

  final Offset point;
  final Size screen;

  static const _size = Size(132, 52);
  static const _distance = 28.0;

  @override
  Widget build(BuildContext context) {
    // Under the finger there is no room, so it stays above the line.
    final corner = Offset(
      (point.dx - _size.width / 2).clamp(0, max(0, screen.width - _size.width)),
      max(0, point.dy - _distance - _size.height),
    );
    return Positioned(
      left: corner.dx,
      top: corner.dy,
      child: IgnorePointer(
        child: RawMagnifier(
          size: _size,
          magnificationScale: 1.8,
          // Without it the shadow also darkens what is inside.
          clipBehavior: Clip.hardEdge,
          focalPointOffset: point - corner - _size.center(Offset.zero),
          decoration: MagnifierDecoration(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(26),
              side: BorderSide(color: Theme.of(context).colorScheme.outline),
            ),
            shadows: kElevationToShadow[3],
          ),
        ),
      ),
    );
  }
}

/// Lights up the text and selects it; lies exactly over the picture.
class _TextLayer extends StatefulWidget {
  const _TextLayer({
    required this.words,
    required this.reader,
    required this.onMoving,
  });

  final PictureWords words;
  final PictureReader reader;
  final ValueChanged<bool> onMoving;

  @override
  State<_TextLayer> createState() => _TextLayerState();
}

class _TextLayerState extends State<_TextLayer> {
  /// The word where the finger was first held.
  LetterRange? _held;

  /// All of the picture but its text.
  late final _rest = _restOf(widget.words);

  static Path _restOf(PictureWords words) {
    final lines = Path();
    for (final line in words.linesOf(words.all)) {
      final edge = min(line.width, line.height) * 0.15;
      lines.addRRect(
        RRect.fromRectAndRadius(line.inflate(edge), Radius.circular(edge * 2)),
      );
    }
    return Path.combine(
      PathOperation.difference,
      Path()..addRect(Offset.zero & words.picture),
      lines.transform(words.toPicture.storage),
    );
  }

  Offset _inPicture(Offset point) =>
      point * (widget.words.picture.width / context.size!.width);

  void _tap(TapUpDetails details) {
    final word = widget.words.wordAt(_inPicture(details.localPosition));
    word == null
        ? widget.reader.clear()
        : widget.reader.select(word.first, word.last);
  }

  void _hold(LongPressStartDetails details) {
    final word = widget.words.wordAt(_inPicture(details.localPosition));
    _held = word;
    if (word == null) return;
    HapticFeedback.selectionClick();
    widget.onMoving(true);
    widget.reader.select(word.first, word.last);
  }

  void _drag(LongPressMoveUpdateDetails details) {
    final held = _held;
    if (held == null) return;
    final word = widget.words.wordNear(_inPicture(details.localPosition));
    // Whole words; the handles are for single letters.
    widget.reader.select(
      min(held.first, word.first),
      max(held.last, word.last),
    );
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTapUp: _tap,
    onLongPressStart: _hold,
    onLongPressMoveUpdate: _drag,
    onLongPressEnd: (_) => widget.onMoving(false),
    onLongPressCancel: () => widget.onMoving(false),
    child: CustomPaint(
      painter: _TextPainter(
        words: widget.words,
        rest: _rest,
        selection: widget.reader.selection,
        color: Theme.of(context).colorScheme.primary,
      ),
    ),
  );
}

class _TextPainter extends CustomPainter {
  _TextPainter({
    required this.words,
    required this.rest,
    required this.selection,
    required this.color,
  });

  final PictureWords words;
  final Path rest;
  final LetterRange? selection;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..scale(size.width / words.picture.width)
      ..drawPath(rest, Paint()..color = const Color(0x59000000));
    if (selection case final selection?) {
      final paint = Paint()..color = color.withValues(alpha: 0.4);
      canvas.transform(words.toPicture.storage);
      for (final line in words.linesOf(selection)) {
        canvas.drawRect(line, paint);
      }
    }
  }

  @override
  bool shouldRepaint(_TextPainter old) =>
      old.words != words || old.selection != selection || old.color != color;
}
