import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../shared/adaptive.dart';
import '../../shared/app_icons.dart';

/// The bar at the top while a document is being changed.
class EditBar extends StatelessWidget implements PreferredSizeWidget {
  const EditBar({
    super.key,
    required this.hint,
    required this.isSaving,
    required this.onClose,
    required this.onUndo,
    required this.onSave,
  });

  final String hint;
  final bool isSaving;
  final VoidCallback onClose;

  /// Null when there is nothing to undo.
  final VoidCallback? onUndo;

  /// Null when there is nothing to save.
  final VoidCallback? onSave;

  static const _progressHeight = 4.0;

  @override
  Size get preferredSize =>
      Size.fromHeight(barHeight + (isSaving ? _progressHeight : 0));

  @override
  Widget build(BuildContext context) {
    return AppBar(
      leading: CloseButton(onPressed: onClose),
      titleSpacing: 0,
      title: Text(
        hint,
        maxLines: 2,
        style: Theme.of(context).textTheme.bodySmall,
      ),
      bottom: !isSaving
          ? null
          : const PreferredSize(
              preferredSize: Size.fromHeight(_progressHeight),
              child: LinearProgressIndicator(),
            ),
      actions: [
        IconButton(
          tooltip: context.l10n.undo,
          onPressed: isSaving ? null : onUndo,
          icon: Icon(AppIcons.undo),
        ),
        const SizedBox(width: 4),
        BarButton(
          label: context.l10n.save,
          onPressed: isSaving ? null : onSave,
        ),
        const SizedBox(width: 12),
      ],
    );
  }
}
