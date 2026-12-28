import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../shared/adaptive.dart';
import '../../shared/app_icons.dart';
import 'found_text_page.dart';
import 'picture_reader.dart';

/// The bar at the top while text is being selected on a picture.
class PictureTextBar extends StatelessWidget implements PreferredSizeWidget {
  const PictureTextBar({
    super.key,
    required this.reader,
    required this.name,
    required this.onClose,
  });

  final PictureReader reader;

  /// The name of the document without its ending.
  final String name;
  final VoidCallback onClose;

  static const _progressHeight = 4.0;

  @override
  Size get preferredSize =>
      Size.fromHeight(barHeight + (reader.isReading ? _progressHeight : 0));

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final words = reader.words;
    return AppBar(
      leading: CloseButton(onPressed: onClose),
      titleSpacing: 0,
      title: Text(
        words == null
            ? l10n.readingText
            : words.isUnsure
            ? l10n.unsureText
            : l10n.selectTextHint,
        maxLines: 2,
        style: Theme.of(context).textTheme.bodySmall,
      ),
      bottom: words != null
          ? null
          : const PreferredSize(
              preferredSize: Size.fromHeight(_progressHeight),
              child: LinearProgressIndicator(),
            ),
      actions: [
        if (words != null) ...[
          IconButton(
            tooltip: l10n.selectAll,
            onPressed: reader.selectAll,
            icon: Icon(AppIcons.selectAll),
          ),
          IconButton(
            tooltip: l10n.openAsText,
            onPressed: () => showFoundText(
              context,
              name: name,
              text: words.textOf(words.all),
              isUnsure: words.isUnsure,
            ),
            icon: Icon(AppIcons.editText),
          ),
          const SizedBox(width: 4),
        ],
      ],
    );
  }
}
