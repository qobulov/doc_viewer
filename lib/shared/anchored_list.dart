import 'dart:math';

import 'package:flutter/material.dart';

/// A list that builds only what is on the screen, in both directions from one
/// item, so a jump into the middle does not lay out everything before it.
class AnchoredList extends StatefulWidget {
  const AnchoredList({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    this.start = 0,
    this.target,
    this.padding = EdgeInsets.zero,
    this.physics,
    this.maxWidth = double.infinity,
  });

  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;

  /// The item at the top of the screen when [target] changes.
  final int start;

  /// What the user went to, for example a search result.
  final Object? target;
  final EdgeInsets padding;
  final ScrollPhysics? physics;

  /// Of the items with their padding. They stand in the middle of a wider
  /// screen, which can be scrolled everywhere.
  final double maxWidth;

  @override
  State<AnchoredList> createState() => AnchoredListState();
}

class AnchoredListState extends State<AnchoredList> {
  static const _center = ValueKey('center');

  final _controller = ScrollController();
  final _items = <int, BuildContext>{};
  late int _start = widget.start;

  /// A new number makes a new scroll view, which begins at [_start].
  int _jumps = 0;

  @override
  void didUpdateWidget(AnchoredList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_start > widget.itemCount) _start = widget.itemCount;
    if (widget.target == oldWidget.target) return;
    _start = widget.start;
    _jumps++;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// The space over the first item belongs to it, so the list begins with it.
  double get _space => _start == 0 ? widget.padding.top : 0;

  /// Makes the item at [y] the one that keeps its place when items change
  /// their height, for example while zooming.
  void anchorAt(double y) {
    final list = context.findRenderObject()! as RenderBox;
    for (final MapEntry(key: index, value: item) in _items.entries) {
      final box = item.findRenderObject();
      if (box is! RenderBox || !box.attached || !box.hasSize) continue;
      final top = box.localToGlobal(Offset.zero, ancestor: list).dy;
      if (y < top || y >= top + box.size.height) continue;
      setState(() => _start = index);
      _controller.position.correctPixels(_space - top);
      return;
    }
  }

  /// Keeps the point at [y] in place when everything gets [ratio] times as
  /// large.
  void scaleAround(double y, double ratio) {
    final position = _controller.position;
    position.correctPixels((position.pixels + y - _space) * ratio - y + _space);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, constraints) =>
        _list(max(0, (constraints.maxWidth - widget.maxWidth) / 2)),
  );

  Widget _list(double margin) {
    final sides =
        widget.padding.copyWith(top: 0, bottom: 0) +
        EdgeInsets.symmetric(horizontal: margin);
    return CustomScrollView(
      key: ValueKey(_jumps),
      controller: _controller,
      physics: widget.physics,
      center: _center,
      slivers: [
        SliverToBoxAdapter(
          child: SizedBox(height: widget.padding.top - _space),
        ),
        SliverPadding(
          padding: sides,
          sliver: SliverList.builder(
            itemCount: _start,
            itemBuilder: (_, index) => _item(_start - 1 - index),
          ),
        ),
        SliverPadding(
          key: _center,
          padding: sides.copyWith(top: _space),
          sliver: SliverList.builder(
            itemCount: widget.itemCount - _start,
            itemBuilder: (_, index) => _item(_start + index),
          ),
        ),
        SliverSafeArea(
          top: false,
          sliver: SliverToBoxAdapter(
            child: SizedBox(height: widget.padding.bottom),
          ),
        ),
      ],
    );
  }

  Widget _item(int index) => _Item(
    key: ValueKey(index),
    index: index,
    items: _items,
    child: Builder(builder: (context) => widget.itemBuilder(context, index)),
  );
}

/// Tells the list which items are laid out now.
class _Item extends StatefulWidget {
  const _Item({
    super.key,
    required this.index,
    required this.items,
    required this.child,
  });

  final int index;
  final Map<int, BuildContext> items;
  final Widget child;

  @override
  State<_Item> createState() => _ItemState();
}

class _ItemState extends State<_Item> {
  @override
  void initState() {
    super.initState();
    widget.items[widget.index] = context;
  }

  @override
  void dispose() {
    // Its place may already be taken by a new one.
    if (widget.items[widget.index] == context) {
      widget.items.remove(widget.index);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
