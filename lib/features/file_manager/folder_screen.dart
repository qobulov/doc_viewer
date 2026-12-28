import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../shared/adaptive.dart';
import '../../shared/app_icons.dart';
import '../../shared/panes.dart';
import '../../shared/platform.dart';
import '../../shared/search_app_bar.dart';
import '../../shared/share_files.dart';
import '../viewer/viewer_message.dart';
import 'entry_views.dart';
import 'favorites.dart';
import 'file_dialogs.dart';
import 'folder_entry.dart';
import 'folder_session.dart';
import 'folder_store.dart';
import 'local_file.dart';

class FolderScreen extends StatefulWidget {
  const FolderScreen({super.key, required this.folder, required this.session});

  final FolderEntry folder;
  final FolderSession session;

  @override
  State<FolderScreen> createState() => _FolderScreenState();
}

class _FolderScreenState extends State<FolderScreen>
    with WidgetsBindingObserver {
  List<FolderEntry>? _entries;
  Object? _loadError;
  final Set<String> _selected = {};

  bool _isSearching = false;
  String _query = '';

  /// The entries in the order and with the filter in [_shownFor]. Sorting a
  /// large folder again for each tap would be slow.
  List<FolderEntry> _shown = const [];
  Object? _shownFor;

  /// Opening or preparing a file; null when idle.
  String? _ownProgress;
  String? get _progress => _ownProgress ?? _session.progress;

  FolderSession get _session => widget.session;
  late int _seenChanges = _session.changes;
  Favorites get _favorites => FavoritesScope.of(context);

  List<FolderEntry> get _selectedEntries => [
    for (final entry in _entries ?? const <FolderEntry>[])
      if (_selected.contains(entry.uri)) entry,
  ];

  List<FolderEntry> _entriesToShow() {
    final entries = _entries ?? const <FolderEntry>[];
    final settings = (entries, _session.sortField, _session.descending, _query);
    if (settings == _shownFor) return _shown;
    final query = _query.toLowerCase();
    _shownFor = settings;
    return _shown = sortEntries(
      [
        for (final entry in entries)
          if (entry.name.toLowerCase().contains(query)) entry,
      ],
      _session.sortField,
      descending: _session.descending,
    );
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _session.addListener(_onSession);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _session.removeListener(_onSession);
    super.dispose();
  }

  void _onSession() {
    if (_seenChanges == _session.changes) return;
    _seenChanges = _session.changes;
    _load();
  }

  /// Other apps may have changed the folder, for example with a download.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final isShown = ModalRoute.of(context)?.isCurrent ?? false;
    if (state == AppLifecycleState.resumed &&
        isShown &&
        _selected.isEmpty &&
        _progress == null) {
      _load();
    }
  }

  Future<void> _load() async {
    List<FolderEntry>? entries;
    Object? error;
    try {
      entries = await _session.store.list(widget.folder);
    } catch (e) {
      error = e;
    }
    if (!mounted) return;
    setState(() {
      _entries = entries;
      _loadError = error;
      _selected.clear();
    });
  }

  void _toggle(FolderEntry entry) => setState(() {
    if (!_selected.remove(entry.uri)) _selected.add(entry.uri);
  });

  void _onTap(FolderEntry entry) {
    if (_progress != null) return;
    if (_selected.isNotEmpty) return _toggle(entry);
    entry.isFolder ? _openFolder(entry) : _openFile(entry);
  }

  void _openFolder(FolderEntry folder) => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => FolderScreen(folder: folder, session: _session),
    ),
  ).then((_) => mounted ? _load() : null);

  Future<void> _openFile(FolderEntry entry) async {
    if (entry.uri == Panes.maybeOf(context)?.openUri) return;
    setState(() => _ownProgress = context.l10n.opening(entry.name));
    LocalFile? file;
    try {
      file = await _session.read(entry);
    } catch (_) {
      _showMessage((l10n) => l10n.cannotOpenNamed(entry.name));
    }
    if (!mounted) return;
    setState(() => _ownProgress = null);
    if (file != null) _session.openFile(file);
  }

  /// Runs [action] for each entry and says at the end which ones failed, also
  /// when the user has left this folder.
  Future<void> _forEach(
    ({
      String Function(int number, int count) progress,
      Localized Function(String names) failure,
    })
    texts,
    List<FolderEntry> entries,
    Future<void> Function(FolderEntry, Stop) action, {
    bool canStop = false,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    final failed = await _session.run(
      entries,
      progress: texts.progress,
      action: action,
      canStop: canStop,
    );
    if (failed.isEmpty || !messenger.mounted) return;
    final message = texts.failure(failed.join(', '))(l10n);
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  /// The document beside the files would save to a name that is not there any
  /// more, so it is closed first; false when the user wants to keep it.
  Future<bool> _letGo(List<FolderEntry> entries) async {
    final panes = Panes.of(context);
    return await panes.closeIf(
      (uri) => entries.any((entry) => isInside(uri, entry.uri)),
    );
  }

  List<String> _siblings([FolderEntry? entry]) => [
    for (final other in _entries ?? const <FolderEntry>[])
      if (other.uri != entry?.uri) other.name,
  ];

  Future<void> _rename() async {
    final entry = _selectedEntries.single;
    final l10n = context.l10n;
    final favorites = _favorites;
    final name = await askNewName(context, entry, _siblings(entry));
    if (name == null || !mounted || !await _letGo([entry])) return;
    await _forEach(
      (
        progress: l10n.renamingOf,
        failure: (names) =>
            (l10n) => l10n.renamingFailed(names),
      ),
      [entry],
      (entry, _) => _session.store.rename(entry, name),
    );
    final entries = await _session.store.list(widget.folder);
    final renamed = entries.where((other) => other.name == name).firstOrNull;
    if (renamed != null) await favorites.renamed(entry, renamed);
  }

  Future<void> _delete() async {
    final entries = _selectedEntries;
    final l10n = context.l10n;
    final favorites = _favorites;
    if (!await confirmDelete(context, entries) || !mounted) return;
    if (!await _letGo(entries)) return;
    await _forEach(
      (
        progress: l10n.deletingOf,
        failure: (names) =>
            (l10n) => l10n.deletingFailed(names),
      ),
      entries,
      (entry, _) async {
        await _session.store.delete(entry);
        await favorites.deleted(entry);
      },
    );
  }

  Future<void> _addFolder() async {
    final name = await askFolderName(context, _siblings());
    if (name == null) return;
    try {
      await _session.store.newFolder(widget.folder, name);
    } catch (_) {
      _showMessage((l10n) => l10n.cannotCreateFolder);
    }
    if (mounted) await _load();
  }

  bool get _areFavorites => _selectedEntries.every(_favorites.holds);

  Future<void> _toggleFavorites() async {
    final change = _areFavorites ? _favorites.remove : _favorites.add;
    final entries = _selectedEntries;
    setState(_selected.clear);
    try {
      for (final entry in entries) {
        await change(entry);
      }
    } catch (_) {
      _showMessage((l10n) => l10n.cannotChangeFavorites);
    }
  }

  void _startCopy({bool isMove = false}) {
    _session.setToCopy(_selectedEntries, isMove: isMove);
    setState(_selected.clear);
  }

  Future<void> _share() async {
    final entries = _selectedEntries;
    final files = <LocalFile>[];
    setState(() => _ownProgress = context.l10n.preparing);
    try {
      for (final entry in entries) {
        files.add(await _session.store.openLocally(entry));
      }
      await shareFiles(files);
    } catch (_) {
      _showMessage((l10n) => l10n.cannotShareFiles);
    }
    if (!mounted) return;
    setState(() {
      _ownProgress = null;
      _selected.clear();
    });
  }

  void _closeSearch() => setState(() {
    _isSearching = false;
    _query = '';
  });

  Future<void> _paste() async {
    final isMove = _session.isMove;
    final store = _session.store;
    final favorites = _favorites;
    final here = {for (final entry in _entries!) entry.uri};
    final entries = [
      for (final entry in _session.toCopy)
        // It is in its place already.
        if (!isMove || !here.contains(entry.uri)) entry,
    ];
    if (isMove && !await _letGo(entries)) return;
    if (!mounted) return;
    _session.setToCopy(const []);
    await _forEach(
      (
        progress: isMove ? context.l10n.movingOf : context.l10n.copyingOf,
        failure: (names) =>
            (l10n) =>
                isMove ? l10n.movingFailed(names) : l10n.copyingFailed(names),
      ),
      entries,
      canStop: true,
      (entry, stop) async {
        if (!isMove) return store.copy(entry, widget.folder, stop);
        await store.move(entry, widget.folder, stop);
        await favorites.deleted(entry);
      },
    );
  }

  void _showMessage(Localized message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message(context.l10n))));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _session,
      builder: (context, _) => PopScope(
        canPop: _selected.isEmpty && !_isSearching,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          _selected.isEmpty ? _closeSearch() : setState(_selected.clear);
        },
        child: Scaffold(
          appBar: _appBar(),
          body: RefreshIndicator.adaptive(onRefresh: _load, child: _body()),
          bottomNavigationBar: _bottomBar(),
        ),
      ),
    );
  }

  PreferredSizeWidget? get _progressLine => _progress == null
      ? null
      : PreferredSize(
          preferredSize: const Size.fromHeight(52),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _progress!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (_session.stop case final stop?)
                      TextButton(
                        onPressed: stop,
                        child: Text(context.l10n.cancel),
                      ),
                  ],
                ),
              ),
              const LinearProgressIndicator(),
            ],
          ),
        );

  PreferredSizeWidget _appBar() {
    if (_selected.isNotEmpty) return _selectionBar();
    if (!_isSearching) return _folderBar();
    return SearchAppBar(
      initialText: _query,
      status: _query.isEmpty ? '' : '${_entriesToShow().length}',
      onChanged: (query) => setState(() => _query = query),
      onClose: _closeSearch,
    );
  }

  VoidCallback? get _onAddFolder =>
      _progress == null && _entries != null ? _addFolder : null;

  AppBar _folderBar() => AppBar(
    title: Text(widget.folder.name),
    bottom: _progressLine,
    actions: [
      if (!isIos)
        IconButton(
          tooltip: context.l10n.newFolder,
          onPressed: _onAddFolder,
          icon: Icon(AppIcons.newFolder),
        ),
      IconButton(
        tooltip: context.l10n.search,
        onPressed: () => setState(() => _isSearching = true),
        icon: Icon(AppIcons.search),
      ),
      if (!isIos)
        IconButton(
          tooltip: _gridLabel,
          onPressed: _session.toggleGrid,
          icon: Icon(_gridIcon),
        ),
      if (isIos)
        AppMenu(
          tooltip: context.l10n.more,
          icon: AppIcons.options,
          actions: [
            MenuAction(
              context.l10n.newFolder,
              _onAddFolder,
              icon: AppIcons.newFolder,
            ),
            MenuAction(_gridLabel, _session.toggleGrid, icon: _gridIcon),
            ..._sortActions,
          ],
        )
      else
        AppMenu(
          tooltip: context.l10n.sort,
          icon: AppIcons.sort,
          actions: _sortActions,
        ),
    ],
  );

  String get _gridLabel =>
      _session.isGrid ? context.l10n.showAsList : context.l10n.showAsGrid;

  IconData get _gridIcon =>
      _session.isGrid ? AppIcons.viewList : AppIcons.gridView;

  List<MenuAction> get _sortActions => [
    for (final field in SortField.values)
      MenuAction(
        field.labelIn(context.l10n),
        () => _session.sortBy(field),
        isChecked: field == _session.sortField,
        startsGroup: field == SortField.values.first,
        mark: field != _session.sortField
            ? null
            : _session.descending
            ? AppIcons.arrowDownward
            : AppIcons.arrowUpward,
      ),
  ];

  // --- Selected files ---

  AppBar _selectionBar() {
    final count = context.l10n.selectedCount(_selected.length);
    return AppBar(
      backgroundColor: isIos
          ? null
          : Theme.of(context).colorScheme.secondaryContainer,
      leading: IconButton(
        tooltip: context.l10n.clearSelection,
        onPressed: () => setState(_selected.clear),
        icon: Icon(AppIcons.close),
      ),
      // Six buttons leave little space on a phone.
      titleSpacing: 0,
      title: Text(isIos ? count : '${_selected.length}', semanticsLabel: count),
      bottom: _progressLine,
      actions: [_selectAllButton(), if (!isIos) ..._selectionActions()],
    );
  }

  Widget _selectAllButton() => IconButton(
    tooltip: context.l10n.selectAll,
    onPressed: () => setState(
      () => _selected.addAll(_entriesToShow().map((entry) => entry.uri)),
    ),
    icon: Icon(AppIcons.selectAll),
  );

  /// At the top on Android, at the bottom on iOS.
  List<Widget> _selectionActions() {
    final isIdle = _progress == null;
    return [
      IconButton(
        tooltip: context.l10n.copy,
        onPressed: isIdle ? _startCopy : null,
        icon: Icon(AppIcons.copy),
      ),
      IconButton(
        tooltip: context.l10n.move,
        onPressed: isIdle ? () => _startCopy(isMove: true) : null,
        icon: Icon(AppIcons.move),
      ),
      if (_selectedEntries.every((entry) => !entry.isFolder))
        IconButton(
          tooltip: context.l10n.share,
          onPressed: isIdle ? _share : null,
          icon: Icon(AppIcons.share),
        ),
      IconButton(
        tooltip: context.l10n.delete,
        onPressed: isIdle ? _delete : null,
        icon: Icon(AppIcons.delete),
      ),
      AppMenu(
        tooltip: context.l10n.more,
        actions: [
          if (_selected.length == 1)
            MenuAction(
              context.l10n.rename,
              isIdle ? _rename : null,
              iosIcon: AppIcons.edit,
            ),
          MenuAction(
            favoriteLabel(context.l10n, isFavorite: _areFavorites),
            _toggleFavorites,
            iosIcon: AppIcons.starBorder,
          ),
        ],
      ),
    ];
  }

  Widget? _bottomBar() {
    if (isIos && _selected.isNotEmpty) {
      return BottomToolbar(children: _selectionActions());
    }
    return _session.toCopy.isEmpty ? null : _pasteBar();
  }

  Widget _pasteBar() {
    final count = _session.toCopy.length;
    return BottomAppBar(
      child: Row(
        children: [
          Expanded(
            child: Text(
              _session.isMove
                  ? '${context.l10n.move}: ${context.l10n.itemCount(count)}'
                  : context.l10n.itemCount(count),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          TextButton(
            onPressed: () => _session.setToCopy(const []),
            child: Text(context.l10n.cancel),
          ),
          const SizedBox(width: 8),
          FilledButton.icon(
            onPressed: _progress == null && _entries != null ? _paste : null,
            icon: Icon(AppIcons.paste),
            label: Text(context.l10n.pasteHere, maxLines: 1),
          ),
        ],
      ),
    );
  }

  Widget _body() {
    if (_loadError != null) {
      return _ScrollableMessage(
        ViewerMessage(
          title: context.l10n.cannotReadFolder,
          detail: context.l10n.cannotReadFolderDetail,
        ),
      );
    }
    final entries = _entries;
    if (entries == null) {
      return const Center(child: CircularProgressIndicator.adaptive());
    }
    if (entries.isEmpty) {
      return _ScrollableMessage(
        ViewerMessage(
          icon: AppIcons.folderOpen,
          title: context.l10n.folderEmpty,
        ),
      );
    }
    final shown = _entriesToShow();
    if (shown.isEmpty) {
      return _ScrollableMessage(
        ViewerMessage(
          icon: AppIcons.searchOff,
          title: context.l10n.nothingFound,
        ),
      );
    }
    return EntryCollection(
      entries: shown,
      isGrid: _session.isGrid,
      selected: _selected,
      isFavorite: _favorites.holds,
      openUri: Panes.maybeOf(context)?.openUri,
      onTap: _onTap,
      onLongPress: (entry) {
        if (_progress == null) _toggle(entry);
      },
    );
  }
}

/// Fills the screen and still scrolls, so pull to refresh works.
class _ScrollableMessage extends StatelessWidget {
  const _ScrollableMessage(this.message);

  final Widget message;

  @override
  Widget build(BuildContext context) => CustomScrollView(
    physics: const AlwaysScrollableScrollPhysics(),
    slivers: [SliverFillRemaining(hasScrollBody: false, child: message)],
  );
}
