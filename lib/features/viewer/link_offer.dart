import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../l10n/l10n.dart';

/// Shows where a link leads. The app has no internet access, so the user can
/// only copy it.
void offerLink(BuildContext context, String link) {
  final messenger = ScaffoldMessenger.of(context);
  final l10n = context.l10n;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        persist: false,
        content: Text(link, maxLines: 2, overflow: TextOverflow.ellipsis),
        action: SnackBarAction(
          label: l10n.copy,
          onPressed: () => Clipboard.setData(ClipboardData(text: link)),
        ),
      ),
    );
}
