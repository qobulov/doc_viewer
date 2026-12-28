import 'package:flutter/material.dart';

import '../app/theme.dart';

/// Rows on one rounded card with thin lines between them, as lists are on iOS.
class GroupedSliver extends StatelessWidget {
  const GroupedSliver({super.key, required this.children, this.indent = 72});

  static const _corner = Radius.circular(12);

  final List<Widget> children;

  /// Where the lines begin: under the text, not under the icons.
  final double indent;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final last = children.length - 1;
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      sliver: DecoratedSliver(
        decoration: BoxDecoration(
          color: colors.groupedCard,
          borderRadius: const BorderRadius.all(_corner),
        ),
        sliver: SliverList.separated(
          itemCount: children.length,
          separatorBuilder: (_, _) => Divider(
            height: 0.5,
            thickness: 0.5,
            indent: indent,
            color: colors.outlineVariant,
          ),
          // A pressed row must not stick out of the corners.
          itemBuilder: (_, index) => Material(
            type: MaterialType.transparency,
            clipBehavior: index == 0 || index == last
                ? Clip.antiAlias
                : Clip.none,
            borderRadius: BorderRadius.vertical(
              top: index == 0 ? _corner : Radius.zero,
              bottom: index == last ? _corner : Radius.zero,
            ),
            child: children[index],
          ),
        ),
      ),
    );
  }
}
