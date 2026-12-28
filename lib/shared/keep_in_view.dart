import 'package:flutter/widgets.dart';

/// Scrolls [child] back onto the screen while it is active, for example when
/// the keyboard opens over it.
class KeepInView extends StatefulWidget {
  const KeepInView({super.key, required this.isActive, required this.child});

  final bool isActive;
  final Widget child;

  @override
  State<KeepInView> createState() => _KeepInViewState();
}

class _KeepInViewState extends State<KeepInView> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scroll();
  }

  @override
  void didUpdateWidget(KeepInView old) {
    super.didUpdateWidget(old);
    if (!old.isActive) _scroll();
  }

  @override
  void didChangeMetrics() => _scroll();

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _scroll() {
    if (!widget.isActive) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      for (final policy in const [
        ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        ScrollPositionAlignmentPolicy.keepVisibleAtStart,
      ]) {
        Scrollable.ensureVisible(context, alignmentPolicy: policy);
      }
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
