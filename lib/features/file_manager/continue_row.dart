import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import 'file_preview.dart';
import 'local_file.dart';

/// The documents read last, as large cards with their first page.
class ContinueRow extends StatelessWidget {
  const ContinueRow({
    super.key,
    required this.files,
    required this.onTap,
    required this.menuFor,
  });

  static const _gap = 10.0;

  /// As many as fit in [width].
  static int countFor(double width) => (width / 200).floor().clamp(2, 4);

  /// Films, pictures and archives have no place to go back to.
  static bool holds(LocalFile file) => const {
    FileCategory.pdf,
    FileCategory.office,
    FileCategory.books,
    FileCategory.text,
    FileCategory.code,
  }.contains(file.category);

  final List<LocalFile> files;
  final ValueChanged<LocalFile> onTap;
  final Widget Function(LocalFile file) menuFor;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final count = countFor(constraints.maxWidth);
      final width = (constraints.maxWidth - _gap * (count - 1)) / count;
      return Row(
        children: [
          for (final (index, file) in files.take(count).indexed)
            Padding(
              padding: EdgeInsets.only(left: index == 0 ? 0 : _gap),
              child: SizedBox(
                width: width,
                child: _Card(
                  key: ValueKey(file.path),
                  file: file,
                  onTap: () => onTap(file),
                  menu: menuFor(file),
                ),
              ),
            ),
        ],
      );
    },
  );
}

class _Card extends StatelessWidget {
  const _Card({
    super.key,
    required this.file,
    required this.onTap,
    required this.menu,
  });

  final LocalFile file;
  final VoidCallback onTap;
  final Widget menu;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card.filled(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AspectRatio(aspectRatio: 1.6, child: FilePreview(file: file)),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 0, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          file.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        Text(
                          file.placeIn(context.l10n) ?? file.kindAndSize,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: file.placeIn(context.l10n) == null
                                ? theme.colorScheme.onSurfaceVariant
                                : theme.colorScheme.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  menu,
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
