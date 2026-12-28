import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../shared/adaptive.dart';
import '../../shared/app_icons.dart';
import '../../shared/platform.dart';

enum SaveChoice { share, toPhone, replace }

/// Where the edited document goes; null when the user goes back to editing.
Future<SaveChoice?> askWhereToSave(
  BuildContext context, {
  required bool canReplace,
}) => isIos
    ? showCupertinoModalPopup<SaveChoice>(
        context: context,
        builder: (_) => _IosSaveSheet(canReplace: canReplace),
      )
    : showModalBottomSheet<SaveChoice>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (_) => _SaveSheet(canReplace: canReplace),
      );

class _IosSaveSheet extends StatelessWidget {
  const _IosSaveSheet({required this.canReplace});

  final bool canReplace;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return CupertinoActionSheet(
      actions: [
        _action(
          context,
          SaveChoice.share,
          l10n.shareCopy,
          l10n.shareCopyDetail,
        ),
        _action(
          context,
          SaveChoice.toPhone,
          l10n.saveCopy,
          l10n.saveCopyDetail,
        ),
        if (canReplace)
          _action(
            context,
            SaveChoice.replace,
            l10n.replaceOriginal,
            l10n.replaceOriginalDetail,
          ),
      ],
      cancelButton: CupertinoActionSheetAction(
        isDefaultAction: true,
        onPressed: () => Navigator.pop(context),
        child: Text(l10n.cancel),
      ),
    );
  }

  Widget _action(
    BuildContext context,
    SaveChoice choice,
    String title,
    String detail,
  ) => CupertinoActionSheetAction(
    onPressed: () => Navigator.pop(context, choice),
    child: Column(
      children: [
        Text(title),
        Text(
          detail,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
      ],
    ),
  );
}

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
              icon: AppIcons.share,
              title: context.l10n.shareCopy,
              detail: context.l10n.shareCopyDetail,
            ),
            _SaveTile(
              choice: SaveChoice.toPhone,
              icon: AppIcons.save,
              title: context.l10n.saveCopy,
              detail: context.l10n.saveCopyDetail,
            ),
            if (canReplace)
              _SaveTile(
                choice: SaveChoice.replace,
                icon: AppIcons.replace,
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
  title: context.l10n.discardTitle,
  detail: context.l10n.discardDetail,
  yes: context.l10n.discard,
);

/// Another app has changed the original since it was opened here.
Future<bool> confirmReplaceNewer(BuildContext context) => _confirm(
  context,
  title: context.l10n.originalIsNewer,
  detail: context.l10n.originalIsNewerDetail,
  yes: context.l10n.replaceAnyway,
);

/// The safe answer is the button that stands out.
Future<bool> _confirm(
  BuildContext context, {
  required String title,
  required String detail,
  required String yes,
}) => confirm(
  context,
  title: title,
  detail: detail,
  yes: yes,
  no: context.l10n.keepEditing,
  isNoStrong: true,
);
