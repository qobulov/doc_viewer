import 'package:flutter/widgets.dart';

/// Watches two fingers without taking part in the contest of gestures, so the
/// lists and buttons below work as before.
class PinchDetector extends StatefulWidget {
  const PinchDetector({
    super.key,
    required this.onStart,
    required this.onUpdate,
    required this.onEnd,
    required this.child,
  });

  /// The place between the fingers.
  final ValueChanged<Offset> onStart;

  /// How much the distance of the fingers has grown since the start.
  final void Function(double scale, Offset center) onUpdate;
  final VoidCallback onEnd;
  final Widget child;

  @override
  State<PinchDetector> createState() => _PinchDetectorState();
}

class _PinchDetectorState extends State<PinchDetector> {
  final _fingers = <int, Offset>{};
  double? _startDistance;

  double get _distance {
    final [first, second] = [..._fingers.values];
    return (first - second).distance;
  }

  Offset get _center {
    final [first, second] = [..._fingers.values];
    return (first + second) / 2;
  }

  void _down(PointerDownEvent event) {
    _fingers[event.pointer] = event.localPosition;
    if (_fingers.length != 2 || _distance < 1) return _stop();
    _startDistance = _distance;
    widget.onStart(_center);
  }

  void _move(PointerMoveEvent event) {
    if (!_fingers.containsKey(event.pointer)) return;
    _fingers[event.pointer] = event.localPosition;
    final start = _startDistance;
    if (start != null) widget.onUpdate(_distance / start, _center);
  }

  void _up(PointerEvent event) {
    _fingers.remove(event.pointer);
    _stop();
  }

  void _stop() {
    if (_startDistance == null) return;
    _startDistance = null;
    widget.onEnd();
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: _down,
    onPointerMove: _move,
    onPointerUp: _up,
    onPointerCancel: _up,
    child: widget.child,
  );
}
