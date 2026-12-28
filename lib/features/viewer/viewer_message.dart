import 'package:flutter/material.dart';

import '../../shared/app_icons.dart';

/// Shown in place of a document that cannot be displayed.
class ViewerMessage extends StatelessWidget {
  const ViewerMessage({
    super.key,
    this.icon,
    required this.title,
    this.detail = '',
    this.action,
  });

  /// A warning when it is null.
  final IconData? icon;
  final String title;
  final String detail;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon ?? AppIcons.errorOutline,
              size: 64,
              color: Theme.of(context).colorScheme.outline,
            ),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Text(detail, textAlign: TextAlign.center),
            if (action case final action?) ...[
              const SizedBox(height: 24),
              action,
            ],
          ],
        ),
      ),
    );
  }
}
