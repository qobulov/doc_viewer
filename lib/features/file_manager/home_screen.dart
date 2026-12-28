import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../l10n/l10n.dart';
import '../../shared/adaptive.dart';
import '../../shared/app_icons.dart';
import '../../shared/grouped_list.dart';
import '../../shared/panes.dart';
import '../../shared/platform.dart';
import '../../shared/save_files.dart';
import '../../shared/share_files.dart';
import '../settings/settings_page.dart';
import '../viewer/text_lines.dart' show isTextFile;
import '../viewer/viewer_screen.dart';
import 'continue_row.dart';
import 'device_file_picker.dart';
import 'favorites.dart';
import 'file_icon.dart';
import 'folder_entry.dart';
import 'folder_screen.dart';
import 'folder_session.dart';
import 'folder_store.dart';
import 'incoming_files.dart';
import 'local_file.dart';
import 'recent_files.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.pickFile,
    required this.folders,
    required this.incoming,
    required this.recent,
  });

  final FilePick pickFile;
  final FolderStore folders;
  final IncomingFiles incoming;
  final RecentFiles recent;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  /// Null until they are read.
  List<LocalFile>? _recentFiles;
  List<FolderEntry> _folders = [];
  DeviceFolders _device = (folders: const [], canAsk: false);
  FileCategory? _filter;

  /// A file is being copied or opened; another tap does not open it twice.
  bool _isOpening = false;
  late final _session = FolderSession(store: widget.folders, openFile: _show);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadDevice();
    _changeFolders(() async {});
    _changeRecent(() async {});
    widget.incoming.listen(_openIncoming);
    _openIncoming();
  }

  Favorites? _favorites;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_favorites != null) return;
    _favorites = FavoritesScope.of(context);
    _favorites!.refresh();
  }

  /// The user may come back from the settings with or without the access.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    _loadDevice();
    _favorites?.refresh();
  }

  Future<void> _loadDevice() async {
    try {
      final device = await widget.folders.deviceFolders();
      if (mounted) setState(() => _device = device);
    } catch (_) {
      // The folders the user adds still work.
    }
  }

  /// Over both panes: the settings belong to neither.
  Future<void> _openSettings() async {
    await Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            SettingsPage(folders: widget.folders, recent: widget.recent),
      ),
    );
    // The list may have been cleared.
    if (mounted) await _changeRecent(() async {});
  }

  Future<void> _askForDevice() async {
    try {
      await widget.folders.askForDevice();
    } catch (_) {
      _showMessage((l10n) => l10n.cannotOpenSettings);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _session.dispose();
    super.dispose();
  }

  /// Runs [change] and shows the folders that are there after it.
  Future<void> _changeFolders(Future<void> Function() change) async {
    try {
      await change();
      final folders = await widget.folders.savedFolders();
      if (mounted) setState(() => _folders = folders);
      // On iOS the files in them can be read only now.
      await _favorites?.refresh();
    } catch (error) {
      _showMessage((l10n) => l10n.cannotUpdateFolders('$error'));
    }
  }

  Future<void> _changeRecent(Future<void> Function() change) async {
    var files = const <LocalFile>[];
    try {
      await change();
      files = await widget.recent.all();
    } catch (_) {
      _showMessage((l10n) => l10n.cannotReadRecent);
    }
    if (mounted) setState(() => _recentFiles = files);
  }

  void _openFavorite(FolderEntry entry) => entry.isFolder
      ? _openFolder(entry)
      : _openFrom(() => _session.read(entry));

  Future<void> _removeFavorite(FolderEntry entry) async {
    final favorites = FavoritesScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    final index = await favorites.remove(entry);
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          persist: false,
          content: Text(l10n.notFavoriteAnyMore(entry.name)),
          action: SnackBarAction(
            label: l10n.undo,
            onPressed: () => favorites.insert(index, entry),
          ),
        ),
      );
  }

  void _openFolder(FolderEntry folder) => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => FolderScreen(folder: folder, session: _session),
    ),
  );

  Future<void> _pickAndShow() => _openFrom(widget.pickFile);

  Future<void> _openIncoming() => _openFrom(
    widget.incoming.take,
    whenClosed: widget.incoming.returnToSender,
  );

  /// Shows the file from [source], if there is one.
  Future<void> _openFrom(
    Future<LocalFile?> Function() source, {
    Future<void> Function()? whenClosed,
  }) async {
    setState(() => _isOpening = true);
    LocalFile? file;
    try {
      file = await source();
      if (file != null) file = await _dated(file);
    } catch (_) {
      _showMessage((l10n) => l10n.cannotOpenFile);
    }
    if (!mounted) return;
    setState(() => _isOpening = false);
    if (file == null) return;
    if (await _show(file)) await whenClosed?.call();
  }

  /// Completes when the file is not on the screen any more: with true when the
  /// user has closed it, not opened another one.
  Future<bool> _show(LocalFile file) async {
    final panes = Panes.of(context);
    if (!await panes.canLeave() || !mounted) return false;
    var shown = file;
    final isText = file.category == FileCategory.other && isTextFile(file.path);
    if (file.category.staysInRecent || isText) {
      await _changeRecent(() async => shown = await widget.recent.add(file));
    }
    if (!mounted) return false;
    final isClosed = await panes.open(
      ViewerScreen(file: shown, recent: widget.recent),
      uri: file.uri,
    );
    if (isClosed) await widget.recent.closed();
    if (mounted) await _changeRecent(() async {});
    // It may have been changed.
    await _favorites?.refresh();
    return isClosed;
  }

  /// The picker and other apps do not tell when the original was changed.
  static Future<LocalFile> _dated(LocalFile file) async {
    if (file.uri == null || file.modified != 0) return file;
    try {
      return file.copyWith(modified: await modifiedOf(file.uri!));
    } catch (_) {
      return file;
    }
  }

  /// A recent file is a copy; when its original has been changed since, for
  /// example by a new download, that is what the user means.
  Future<LocalFile> _newest(LocalFile file) async {
    final uri = file.uri;
    if (uri == null) return file;
    try {
      final modified = await modifiedOf(uri);
      if (modified == null || !isOtherTime(modified, file.modified)) {
        return file;
      }
      final original = await widget.folders.openLocally(
        FolderEntry(
          uri: uri,
          name: file.name,
          isFolder: false,
          modified: modified,
        ),
      );
      return original.copyWith(page: file.page);
    } catch (_) {
      return file; // The original cannot be read now.
    }
  }

  Future<void> _share(LocalFile file) async {
    try {
      await shareFiles([file]);
    } catch (_) {
      _showMessage((l10n) => l10n.cannotShareFile);
    }
  }

  Future<void> _saveToPhone(LocalFile file) async {
    try {
      if (await saveToPhone(file)) _showMessage((l10n) => l10n.saved);
    } catch (_) {
      _showMessage((l10n) => l10n.cannotSaveFile);
    }
  }

  void _showMessage(Localized message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message(context.l10n))));
  }

  void _toggleFilter(FileCategory category) =>
      setState(() => _filter = _filter == category ? null : category);

  Widget _menuFor(LocalFile file) => AppMenu(
    tooltip: context.l10n.fileOptions,
    actions: [
      MenuAction(
        favoriteLabel(
          context.l10n,
          isFavorite: FavoritesScope.of(context).entryOf(file) != null,
        ),
        () => toggleFavorite(context, file),
        iosIcon: AppIcons.starBorder,
      ),
      MenuAction(
        context.l10n.share,
        () => _share(file),
        iosIcon: AppIcons.share,
      ),
      MenuAction(
        context.l10n.saveToPhone,
        () => _saveToPhone(file),
        iosIcon: AppIcons.save,
      ),
      MenuAction(
        context.l10n.removeFromRecent,
        () => _changeRecent(() => widget.recent.remove(file)),
        iosIcon: AppIcons.close,
        startsGroup: true,
      ),
    ],
  );

  static Widget _wide(
    List<Widget> children, {
    double top = 0,
    double bottom = 0,
  }) => SliverPadding(
    padding: EdgeInsets.fromLTRB(16, top, 16, bottom),
    sliver: SliverList.list(children: children),
  );

  static Widget _title(String text) =>
      _wide([_SectionTitle(text)], top: 16, bottom: 12);

  @override
  Widget build(BuildContext context) {
    final body = SafeArea(
      // The large title of iOS knows how high the bar of the clock is.
      top: !isIos,
      bottom: false,
      child: LayoutBuilder(
        builder: (context, constraints) =>
            _content(ContinueRow.countFor(constraints.maxWidth - 32)),
      ),
    );
    if (isIos) {
      return Scaffold(
        backgroundColor: Theme.of(context).colorScheme.groupedPage,
        body: body,
      );
    }
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 72,
        title: Text(
          context.l10n.myFiles,
          style: Theme.of(context).textTheme.headlineMedium
              ?.copyWith(fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            tooltip: context.l10n.settings,
            onPressed: _openSettings,
            icon: Icon(AppIcons.settings),
          ),
          const SizedBox(width: 8),
        ],
        bottom: !_isOpening
            ? null
            : const PreferredSize(
                preferredSize: Size.fromHeight(4),
                child: LinearProgressIndicator(),
              ),
      ),
      body: body,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _isOpening ? null : _pickAndShow,
        icon: Icon(AppIcons.add),
        label: Text(context.l10n.openFile),
      ),
    );
  }

  /// The large title that becomes small when the list is scrolled.
  Widget _iosBar() => CupertinoSliverNavigationBar(
    largeTitle: Text(context.l10n.myFiles),
    border: null,
    transitionBetweenRoutes: false,
    padding: const EdgeInsetsDirectional.only(start: 16, end: 8),
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_isOpening)
          SizedBox.square(
            dimension: barHeight,
            child: const CupertinoActivityIndicator(),
          )
        else
          IconButton(
            tooltip: context.l10n.openFile,
            onPressed: _pickAndShow,
            color: Theme.of(context).colorScheme.primary,
            icon: Icon(AppIcons.add),
          ),
        IconButton(
          tooltip: context.l10n.settings,
          onPressed: _openSettings,
          color: Theme.of(context).colorScheme.primary,
          icon: Icon(AppIcons.settings),
        ),
      ],
    ),
  );

  Widget _content(int cards) {
    final favorites = FavoritesScope.of(context).shown;
    final recent = _recentFiles;
    final started = [...?recent?.where(ContinueRow.holds).take(cards)];
    final files = [
      for (final file in recent ?? const <LocalFile>[])
        if (_filter == null
            ? !started.contains(file)
            : file.category == _filter)
          file,
    ];
    return CustomScrollView(
      slivers: [
        if (isIos) _iosBar(),
        if (started.isNotEmpty) ...[
          _title(context.l10n.continueTitle),
          _wide([
            ContinueRow(
              files: started,
              onTap: (file) => _openFrom(() => _newest(file)),
              menuFor: _menuFor,
            ),
          ], bottom: 8),
        ],
        if (favorites.isNotEmpty) ...[
          _title(context.l10n.favorites),
          _TileGrid(
            children: [
              for (final entry in favorites)
                _FavoriteTile(
                  entry: entry,
                  onTap: () => _openFavorite(entry),
                  onRemove: () => _removeFavorite(entry),
                ),
            ],
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 8)),
        ],
        _title(context.l10n.folders),
        if (_device.canAsk)
          _wide([_AllFilesTile(onTap: _askForDevice)], bottom: 8),
        _TileGrid(
          children: [
            for (final folder in _device.folders)
              _FolderTile(
                folder: folder,
                glyph: AppIcons.storage,
                onTap: () => _openFolder(folder),
              ),
            for (final folder in _folders)
              _FolderTile(
                folder: folder,
                onTap: () => _openFolder(folder),
                onForget: () =>
                    _changeFolders(() => widget.folders.forgetFolder(folder)),
              ),
            _AddFolderTile(
              onTap: () => _changeFolders(widget.folders.addFolder),
            ),
          ],
        ),
        if (_folders.isEmpty && _device.folders.isEmpty)
          _wide([Text(context.l10n.chooseFolderHint)], top: 8),
        // Not when all of them are in the cards.
        if (files.isNotEmpty || _filter != null || started.isEmpty)
          _title(context.l10n.recentFiles),
        if (files.isNotEmpty || _filter != null)
          _wide([
            _CategoryChips(
              categories: {for (final file in recent!) file.category, ?_filter},
              selected: _filter,
              onTap: _toggleFilter,
            ),
          ], bottom: 12),
        if (recent != null &&
            files.isEmpty &&
            (_filter != null || started.isEmpty))
          _wide([
            _EmptyState(filter: _filter),
            // There is no large button at the bottom on iOS.
            if (isIos && _filter == null)
              FilledButton(
                onPressed: _isOpening ? null : _pickAndShow,
                child: Text(context.l10n.openFile),
              ),
          ]),
        _TileGrid(
          children: [
            for (final file in files)
              _FileTile(
                file: file,
                onTap: () => _openFrom(() => _newest(file)),
                menu: _menuFor(file),
              ),
          ],
        ),
        // Keeps the last file clear of the button.
        SliverToBoxAdapter(child: SizedBox(height: isIos ? 64 : 112)),
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: isIos
        ? Theme.of(context).textTheme.titleLarge
        : Theme.of(context).textTheme.titleMedium
              ?.copyWith(fontWeight: FontWeight.bold),
  );
}

/// One column on a phone, two or three on a tablet; one card with rows on iOS.
class _TileGrid extends StatelessWidget {
  const _TileGrid({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => isIos
      ? GroupedSliver(children: children)
      : SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          sliver: SliverGrid.builder(
            gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 460,
              // Two lines of text of the size the user has chosen.
              mainAxisExtent: 28 + MediaQuery.textScalerOf(context).scale(44),
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
            ),
            itemCount: children.length,
            itemBuilder: (_, index) => children[index],
          ),
        );
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.icon,
    required this.title,
    required this.onTap,
    this.details,
    this.menu,
  });

  final Widget icon;
  final String title;
  final String? details;
  final VoidCallback onTap;
  final Widget? menu;

  @override
  Widget build(BuildContext context) {
    if (!isIos) {
      return Card.filled(clipBehavior: Clip.antiAlias, child: _row(context));
    }
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 60),
      child: _row(context),
    );
  }

  Widget _row(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.only(left: 14),
        child: Row(
          children: [
            // Names stand in one line, whatever the icon.
            isIos ? SizedBox(width: 44, child: Center(child: icon)) : icon,
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: isIos
                        ? theme.textTheme.bodyLarge
                        : theme.textTheme.bodyLarge?.copyWith(
                            fontWeight: FontWeight.w500,
                          ),
                  ),
                  if (details case final details?)
                    Text(
                      details,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
            menu ?? (isIos ? const _Chevron() : const SizedBox(width: 14)),
          ],
        ),
      ),
    );
  }
}

/// Says that a row opens a page.
class _Chevron extends StatelessWidget {
  const _Chevron();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 14),
    child: Icon(
      AppIcons.chevronRight,
      size: 16,
      color: Theme.of(context).colorScheme.outline,
    ),
  );
}

class _FolderTile extends StatelessWidget {
  const _FolderTile({
    required this.folder,
    required this.onTap,
    this.glyph,
    this.onForget,
  });

  final FolderEntry folder;
  final VoidCallback onTap;
  final IconData? glyph;

  /// Null for the storage of the device.
  final VoidCallback? onForget;

  @override
  Widget build(BuildContext context) => _Tile(
    icon: FolderIcon(glyph: glyph, size: 40),
    title: folder.name,
    onTap: onTap,
    menu: onForget == null
        ? null
        : AppMenu(
            tooltip: context.l10n.folderOptions,
            actions: [
              MenuAction(
                context.l10n.removeFromList,
                onForget,
                iosIcon: AppIcons.close,
              ),
            ],
          ),
  );
}

class _FavoriteTile extends StatelessWidget {
  const _FavoriteTile({
    required this.entry,
    required this.onTap,
    required this.onRemove,
  });

  final FolderEntry entry;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) => _Tile(
    icon: entry.isFolder ? const FolderIcon(size: 40) : FileIcon.entry(entry),
    title: entry.name,
    details: entry.isFolder ? null : entry.kindAndSize,
    onTap: onTap,
    menu: IconButton(
      tooltip: favoriteLabel(context.l10n, isFavorite: true),
      onPressed: onRemove,
      icon: Icon(AppIcons.star, color: favoriteColor),
    ),
  );
}

class _AllFilesTile extends StatelessWidget {
  const _AllFilesTile({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card.filled(
    clipBehavior: Clip.antiAlias,
    color: Theme.of(context).colorScheme.primaryContainer,
    child: ListTile(
      leading: Icon(AppIcons.storage, size: 30),
      title: Text(context.l10n.showAllFiles),
      subtitle: Text(context.l10n.showAllFilesDetail),
      onTap: onTap,
    ),
  );
}

class _AddFolderTile extends StatelessWidget {
  const _AddFolderTile({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return _Tile(
      icon: SizedBox.square(
        dimension: 40,
        child: Icon(
          AppIcons.newFolder,
          size: isIos ? 32 : 40,
          color: isIos ? colors.primary : colors.outline,
        ),
      ),
      title: context.l10n.addFolder,
      onTap: onTap,
      menu: isIos ? const SizedBox(width: 14) : null,
    );
  }
}

class _CategoryChips extends StatelessWidget {
  const _CategoryChips({
    required this.categories,
    required this.selected,
    required this.onTap,
  });

  /// Only the ones that the recent files have.
  final Set<FileCategory> categories;
  final FileCategory? selected;
  final ValueChanged<FileCategory> onTap;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        for (final category in FileCategory.values)
          if (categories.contains(category))
            FilterChip(
              avatar: Icon(category.icon, color: category.color),
              label: Text(category.labelIn(context.l10n)),
              showCheckmark: false,
              selected: category == selected,
              onSelected: (_) => onTap(category),
            ),
      ],
    );
  }
}

class _FileTile extends StatelessWidget {
  const _FileTile({
    required this.file,
    required this.onTap,
    required this.menu,
  });

  final LocalFile file;
  final VoidCallback onTap;
  final Widget menu;

  @override
  Widget build(BuildContext context) => _Tile(
    icon: FileIcon(name: file.name, path: file.path),
    title: file.name,
    details: [
      file.kindAndSize,
      ?file.placeIn(context.l10n)?.toLowerCase(),
    ].join(' · '),
    onTap: onTap,
    menu: menu,
  );
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.filter});

  final FileCategory? filter;

  @override
  Widget build(BuildContext context) {
    final title = filter == null
        ? context.l10n.recentEmpty
        : context.l10n.noRecentIn(filter!.labelIn(context.l10n));
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Column(
        children: [
          Icon(
            AppIcons.folderOpen,
            size: 64,
            color: Theme.of(context).colorScheme.outline,
          ),
          const SizedBox(height: 12),
          Text(title),
        ],
      ),
    );
  }
}
