import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

/// Tells a short tap on a page from a drag, a long press and a double tap. It
/// takes no part in the contest of gestures, so the page works as before.
class PageTaps extends StatefulWidget {
  const PageTaps({
    super.key,
    required this.isEnabled,
    required this.onTap,
    required this.onDrag,
    required this.child,
  });

  final bool isEnabled;
  final VoidCallback onTap;
  final VoidCallback onDrag;
  final Widget child;

  @override
  State<PageTaps> createState() => _PageTapsState();
}

class _PageTapsState extends State<PageTaps> {
  static const _longest = Duration(milliseconds: 250);

  PointerDownEvent? _down;

  /// Runs while a second tap may still come.
  Timer? _tap;

  @override
  void dispose() {
    _tap?.cancel();
    super.dispose();
  }

  void _start(PointerDownEvent event) {
    // A second finger, or a second tap.
    final isFirst = _down == null && !(_tap?.isActive ?? false);
    _tap?.cancel();
    _down = isFirst ? event : null;
  }

  void _move(PointerMoveEvent event) {
    final down = _down;
    if (down == null ||
        (event.position - down.position).distance < kTouchSlop) {
      return;
    }
    _down = null;
    if (widget.isEnabled) widget.onDrag();
  }

  void _end(PointerUpEvent event) {
    final down = _down;
    _down = null;
    if (down == null || event.timeStamp - down.timeStamp > _longest) return;
    _tap = Timer(kDoubleTapTimeout, () {
      if (mounted && widget.isEnabled) widget.onTap();
    });
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: _start,
    onPointerMove: _move,
    onPointerUp: _end,
    onPointerCancel: (_) => _down = null,
    child: widget.child,
  );
}
