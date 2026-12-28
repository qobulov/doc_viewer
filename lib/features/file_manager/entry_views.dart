import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../shared/app_icons.dart';
import '../../shared/platform.dart';
import 'favorites.dart';
import 'file_icon.dart';
import 'folder_entry.dart';
import 'local_file.dart';

/// The content of a folder as a list or a grid.
class EntryCollection extends StatelessWidget {
  const EntryCollection({
    super.key,
    required this.entries,
    required this.isGrid,
    required this.selected,
    required this.onTap,
    required this.onLongPress,
    this.isFavorite,
    this.openUri,
  });

  final List<FolderEntry> entries;
  final bool isGrid;
  final Set<String> selected;

  /// Null where files cannot have a star, as in an archive.
  final bool Function(FolderEntry entry)? isFavorite;

  /// The file that is shown beside the folder.
  final String? openUri;
  final ValueChanged<FolderEntry> onTap;
  final ValueChanged<FolderEntry> onLongPress;

  @override
  Widget build(BuildContext context) {
    if (!isGrid) {
      return ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding:
            EdgeInsets.symmetric(horizontal: isIos ? 0 : 8) +
            EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
        itemCount: entries.length,
        separatorBuilder: (_, _) =>
            isIos ? const Divider(indent: 72) : const SizedBox.shrink(),
        itemBuilder: (context, index) => _listItem(context, entries[index]),
      );
    }
    return GridView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding:
          const EdgeInsets.all(12) +
          EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 140,
        mainAxisExtent: 140,
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
      ),
      itemCount: entries.length,
      itemBuilder: (context, index) => _gridItem(context, entries[index]),
    );
  }

  bool _isSelected(FolderEntry entry) => selected.contains(entry.uri);

  bool _isOpen(FolderEntry entry) => openUri == entry.uri;

  bool _hasStar(FolderEntry entry) => isFavorite?.call(entry) ?? false;

  static Widget _star(BuildContext context) => Icon(
    AppIcons.star,
    size: 20,
    color: favoriteColor,
    semanticLabel: context.l10n.favorite,
  );

  Widget _icon(BuildContext context, FolderEntry entry, double size) {
    if (_isSelected(entry)) {
      return Icon(
        AppIcons.checkCircle,
        size: size,
        color: Theme.of(context).colorScheme.primary,
      );
    }
    return entry.isFolder
        ? FolderIcon(size: size)
        : FileIcon.entry(entry, size: size);
  }

  Widget _listItem(BuildContext context, FolderEntry entry) {
    final details = [
      if (!entry.isFolder && entry.size >= 0) formatSize(entry.size),
      formatDate(entry.modified),
    ].where((detail) => detail.isNotEmpty).join(' · ');
    return ListTile(
      selected: _isSelected(entry),
      selectedTileColor: Theme.of(context).colorScheme.secondaryContainer,
      tileColor: _isOpen(entry)
          ? Theme.of(context).colorScheme.surfaceContainerHighest
          : null,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(isIos ? 0 : 16),
      ),
      contentPadding: EdgeInsets.symmetric(horizontal: isIos ? 16 : 12),
      leading: _icon(context, entry, 44),
      title: Text(entry.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: details.isEmpty ? null : Text(details),
      trailing: _hasStar(entry) ? _star(context) : null,
      onTap: () => onTap(entry),
      onLongPress: () => onLongPress(entry),
    );
  }

  Widget _gridItem(BuildContext context, FolderEntry entry) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      selected: _isSelected(entry),
      child: Card.filled(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        color: _isSelected(entry)
            ? colors.secondaryContainer
            : _isOpen(entry)
            ? colors.surfaceContainerHighest
            // Files stand on the page itself there.
            : isIos
            ? Colors.transparent
            : null,
        child: InkWell(
          onTap: () => onTap(entry),
          onLongPress: () => onLongPress(entry),
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Badge(
                  isLabelVisible: _hasStar(entry),
                  backgroundColor: Colors.transparent,
                  padding: EdgeInsets.zero,
                  largeSize: 20,
                  label: _star(context),
                  child: _icon(context, entry, 56),
                ),
                const SizedBox(height: 8),
                Flexible(
                  child: Text(
                    entry.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
