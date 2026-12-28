import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';

enum SaveChoice { share, toPhone, replace }

/// Where the edited document goes; null when the user goes back to editing.
Future<SaveChoice?> askWhereToSave(
  BuildContext context, {
  required bool canReplace,
}) => showModalBottomSheet<SaveChoice>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (_) => _SaveSheet(canReplace: canReplace),
);

class _SaveSheet extends StatelessWidget {
  const _SaveSheet({required this.canReplace});

  final bool canReplace;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _SaveTile(
              choice: SaveChoice.share,
              icon: Icons.share_rounded,
              title: context.l10n.shareCopy,
              detail: context.l10n.shareCopyDetail,
            ),
            _SaveTile(
              choice: SaveChoice.toPhone,
              icon: Icons.save_alt_rounded,
              title: context.l10n.saveCopy,
              detail: context.l10n.saveCopyDetail,
            ),
            if (canReplace)
              _SaveTile(
                choice: SaveChoice.replace,
                icon: Icons.published_with_changes_rounded,
                title: context.l10n.replaceOriginal,
                detail: context.l10n.replaceOriginalDetail,
              ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }
}

class _SaveTile extends StatelessWidget {
  const _SaveTile({
    required this.choice,
    required this.icon,
    required this.title,
    required this.detail,
  });

  final SaveChoice choice;
  final IconData icon;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) => ListTile(
    leading: Icon(icon),
    title: Text(title),
    subtitle: Text(detail),
    onTap: () => Navigator.pop(context, choice),
  );
}

Future<bool> confirmDiscard(BuildContext context) => _confirm(
  context,
  title: (l10n) => l10n.discardTitle,
  detail: (l10n) => l10n.discardDetail,
  yes: (l10n) => l10n.discard,
);

/// Another app has changed the original since it was opened here.
Future<bool> confirmReplaceNewer(BuildContext context) => _confirm(
  context,
  title: (l10n) => l10n.originalIsNewer,
  detail: (l10n) => l10n.originalIsNewerDetail,
  yes: (l10n) => l10n.replaceAnyway,
);

/// The safe answer is the button that stands out.
Future<bool> _confirm(
  BuildContext context, {
  required Localized title,
  required Localized detail,
  required Localized yes,
}) async {
  final isYes = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title(context.l10n)),
      content: Text(detail(context.l10n)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(yes(context.l10n)),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(context.l10n.keepEditing),
        ),
      ],
    ),
  );
  return isYes ?? false;
}
