import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../l10n/l10n.dart';
import '../../shared/app_icons.dart';
import 'markup_session.dart';

/// Lies over the PDF viewer while the user marks the document: one finger
/// draws, two fingers move and zoom the page as usual.
class MarkupLayer extends StatefulWidget {
  const MarkupLayer({
    super.key,
    required this.session,
    required this.controller,
    required this.onRedrawSignature,
  });

  final MarkupSession session;
  final PdfViewerController controller;
  final VoidCallback onRedrawSignature;

  @override
  State<MarkupLayer> createState() => _MarkupLayerState();
}

class _MarkupLayerState extends State<MarkupLayer> {
  final _fingers = <int>{};
  PageOnScreen? _page;

  void _start(Offset position) {
    final page = PageOnScreen.at(widget.controller, position);
    _page = page;
    if (page != null) {
      widget.session.startLine(page.number, page.fromScreen(position));
    }
  }

  void _move(Offset position) {
    final page = _page;
    if (page != null) widget.session.extendLine(page.fromScreen(position));
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        _drawingArea(),
        // Not inside the drawing area, which would take the drag for itself.
        ListenableBuilder(
          listenable: Listenable.merge([widget.session, widget.controller]),
          builder: (context, _) => Stack(children: [?_signatureFrame()]),
        ),
      ],
    );
  }

  Widget _drawingArea() => Listener(
    behavior: HitTestBehavior.translucent,
    onPointerDown: (event) => _fingers.add(event.pointer),
    onPointerUp: (event) => _fingers.remove(event.pointer),
    onPointerCancel: (event) => _fingers.remove(event.pointer),
    child: RawGestureDetector(
      behavior: HitTestBehavior.translucent,
      gestures: {
        _OneFingerRecognizer:
            GestureRecognizerFactoryWithHandlers<_OneFingerRecognizer>(
              () => _OneFingerRecognizer(() => _fingers.isNotEmpty),
              (recognizer) => recognizer
                ..onStart = _start
                ..onMove = _move
                ..onEnd = widget.session.endLine
                ..onCancel = widget.session.cancelLine,
            ),
      },
      child: IgnorePointer(
        child: CustomPaint(
          painter: _MarksPainter(widget.session, widget.controller),
        ),
      ),
    ),
  );

  Widget? _signatureFrame() {
    final placed = widget.session.placed;
    if (placed == null) return null;
    final page = PageOnScreen(widget.controller, placed.pageNumber);
    return Positioned.fromRect(
      rect: page.toScreen(placed.box).inflate(_SignatureFrame.margin),
      child: _SignatureFrame(
        onMove: (distance) =>
            widget.session.moveSignature(distance / page.scale, page.size),
        onResize: (distance) =>
            widget.session.resizeSignature(distance / page.scale, page.size),
        onRemove: widget.session.undo,
        onRedraw: widget.onRedrawSignature,
      ),
    );
  }
}

/// Where a page is at the moment, in the coordinates of the viewer.
class PageOnScreen {
  PageOnScreen(this._controller, this.number);

  static PageOnScreen? at(PdfViewerController controller, Offset position) {
    final hit = controller.getPdfPageHitTestResult(
      controller.localToDocument(position),
      useDocumentLayoutCoordinates: true,
    );
    return hit == null ? null : PageOnScreen(controller, hit.page.pageNumber);
  }

  final PdfViewerController _controller;
  final int number;

  Rect get _inDocument => _controller.layout.pageLayouts[number - 1];

  /// In the units of the page.
  Size get size => _controller.pages[number - 1].size;

  double get scale => _controller.currentZoom * _inDocument.width / size.width;

  Offset get topLeft =>
      (_inDocument.topLeft - _controller.localToDocument(Offset.zero)) *
      _controller.currentZoom;

  Offset fromScreen(Offset position) {
    final point = (position - topLeft) / scale;
    return Offset(
      point.dx.clamp(0, size.width),
      point.dy.clamp(0, size.height),
    );
  }

  Rect toScreen(Rect box) => topLeft + box.topLeft * scale & box.size * scale;

  /// The part of the page that is on the screen.
  Rect get visiblePart {
    final visible = _controller.visibleRect.intersect(_inDocument);
    final toPage = size.width / _inDocument.width;
    return (visible.topLeft - _inDocument.topLeft) * toPage &
        visible.size * toPage;
  }
}

class _MarksPainter extends CustomPainter {
  _MarksPainter(this.session, this.controller)
    : super(repaint: Listenable.merge([session, controller]));

  final MarkupSession session;
  final PdfViewerController controller;

  @override
  void paint(Canvas canvas, Size size) {
    if (!controller.isReady) return;
    canvas.clipRect(Offset.zero & size);
    for (final mark in session.marks) {
      final page = PageOnScreen(controller, mark.pageNumber);
      canvas
        ..save()
        ..translate(page.topLeft.dx, page.topLeft.dy)
        ..scale(page.scale);
      mark.paint(canvas);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_MarksPainter old) =>
      old.session != session || old.controller != controller;
}

/// Takes a single finger, but leaves the gesture to the viewer when a second
/// finger comes before the first one has moved.
class _OneFingerRecognizer extends OneSequenceGestureRecognizer {
  _OneFingerRecognizer(this._isOtherFingerDown);

  static const _slop = 4.0;

  final bool Function() _isOtherFingerDown;
  late ValueChanged<Offset> onStart;
  late ValueChanged<Offset> onMove;
  late VoidCallback onEnd;
  late VoidCallback onCancel;

  Offset _down = Offset.zero;
  bool _isDrawing = false;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    if (_isOtherFingerDown()) {
      if (!_isDrawing) resolve(GestureDisposition.rejected);
      return;
    }
    super.addAllowedPointer(event);
    _down = event.localPosition;
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerMoveEvent) {
      final isMoving = (event.localPosition - _down).distance > _slop;
      if (!_isDrawing && isMoving) resolve(GestureDisposition.accepted);
      if (_isDrawing) onMove(event.localPosition);
    } else if (event is PointerUpEvent) {
      resolve(GestureDisposition.accepted);
      if (_isDrawing) onEnd();
      _isDrawing = false;
    } else if (event is PointerCancelEvent) {
      if (_isDrawing) onCancel();
      _isDrawing = false;
    }
    stopTrackingIfPointerNoLongerDown(event);
  }

  @override
  void acceptGesture(int pointer) {
    if (_isDrawing) return;
    _isDrawing = true;
    onStart(_down);
  }

  @override
  void rejectGesture(int pointer) => stopTrackingPointer(pointer);

  @override
  void didStopTrackingLastPointer(int pointer) => _isDrawing = false;

  @override
  String get debugDescription => 'one finger';
}

class _SignatureFrame extends StatelessWidget {
  const _SignatureFrame({
    required this.onMove,
    required this.onResize,
    required this.onRemove,
    required this.onRedraw,
  });

  /// Room for the buttons on the corners.
  static const margin = 24.0;

  final ValueChanged<Offset> onMove;
  final ValueChanged<double> onResize;
  final VoidCallback onRemove;
  final VoidCallback onRedraw;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return Stack(
      children: [
        Positioned.fill(
          child: Padding(
            padding: const EdgeInsets.all(margin),
            child: Semantics(
              label: context.l10n.signatureMove,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onPanUpdate: (details) => onMove(details.delta),
                child: DecoratedBox(
                  decoration: BoxDecoration(border: Border.all(color: color)),
                ),
              ),
            ),
          ),
        ),
        Align(
          alignment: Alignment.topLeft,
          child: _Corner(
            icon: AppIcons.close,
            label: context.l10n.signatureRemove,
            onTap: onRemove,
          ),
        ),
        Align(
          alignment: Alignment.topRight,
          child: _Corner(
            icon: AppIcons.edit,
            label: context.l10n.signatureNew,
            onTap: onRedraw,
          ),
        ),
        Align(
          alignment: Alignment.bottomRight,
          child: GestureDetector(
            onPanUpdate: (details) => onResize(details.delta.dx),
            // The arrows of the icon point to the other two corners.
            child: RotatedBox(
              quarterTurns: 1,
              child: _Corner(
                icon: AppIcons.openInFull,
                label: context.l10n.dragResize,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Corner extends StatelessWidget {
  const _Corner({required this.icon, required this.label, this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      label: label,
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox.square(
          dimension: 48,
          child: Center(
            child: CircleAvatar(
              radius: 13,
              backgroundColor: colors.primary,
              child: Icon(icon, size: 16, color: colors.onPrimary),
            ),
          ),
        ),
      ),
    );
  }
}
