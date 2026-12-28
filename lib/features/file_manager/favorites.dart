import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import '../../l10n/l10n.dart';
import '../../shared/app_folder.dart';
import 'device_storage.dart';
import 'folder_entry.dart';
import 'local_file.dart';

/// The files and folders the user has marked with a star. They are links to the
/// originals. A file from another app has no original that stays, so the app
/// keeps a copy of it.
class Favorites extends ChangeNotifier {
  Favorites({this._parent});

  /// Null in tests: nothing is kept.
  final Future<Directory> Function()? _parent;
  Directory? _copies;
  List<FolderEntry> _entries = [];

  /// Files that are not there now, for example on a card that is taken out.
  Set<String> _missing = {};
  Future<void> _saving = Future.value();

  static Future<Favorites> load() async {
    final favorites = Favorites(parent: getApplicationSupportDirectory);
    try {
      await favorites._load();
    } on Object {
      // The first start, or a damaged file; the app must still open.
    }
    return favorites;
  }

  /// In the order in which the user has added them.
  List<FolderEntry> get shown => [
    for (final entry in _entries)
      if (!_missing.contains(entry.uri)) entry,
  ];

  bool holds(FolderEntry entry) =>
      _entries.any((other) => other.uri == entry.uri);

  /// Null when [file] has no star.
  FolderEntry? entryOf(LocalFile file) => _entries
      .where(
        (entry) => file.uri == null
            ? _isCopy(entry) &&
                  entry.name == file.name &&
                  entry.size == file.size
            : entry.uri == file.uri,
      )
      .firstOrNull;

  /// A signature key must not stay in the app, and films are too large.
  static bool canHold(LocalFile file) =>
      file.uri != null || (file.path.isNotEmpty && file.category.staysInRecent);

  Future<void> add(FolderEntry entry) => insert(_entries.length, entry);

  Future<void> insert(int index, FolderEntry entry) async {
    if (holds(entry)) return;
    _entries.insert(index.clamp(0, _entries.length), entry);
    await _changed();
  }

  Future<void> addFile(LocalFile file) async {
    final uri = file.uri ?? await _copy(file);
    await add(
      FolderEntry(uri: uri, name: file.name, isFolder: false, size: file.size),
    );
  }

  /// Returns the place it had, to put it back. A copy stays until the next
  /// start for the same reason.
  Future<int> remove(FolderEntry entry) async {
    final index = _entries.indexWhere((other) => other.uri == entry.uri);
    if (index < 0) return index;
    _entries.removeAt(index);
    await _changed();
    return index;
  }

  /// Follows a new name, also of a folder around the entries.
  Future<void> renamed(FolderEntry old, FolderEntry renamed) async {
    if (!_entries.any((entry) => _isIn(old, entry))) return;
    _entries = [
      for (final entry in _entries)
        if (!_isIn(old, entry))
          entry
        else
          FolderEntry(
            uri: entry.uri.replaceFirst(old.uri, renamed.uri),
            name: entry.uri == old.uri ? renamed.name : entry.name,
            isFolder: entry.isFolder,
            size: entry.size,
            modified: entry.modified,
          ),
    ];
    await _changed();
  }

  Future<void> deleted(FolderEntry gone) async {
    if (!_entries.any((entry) => _isIn(gone, entry))) return;
    _entries.removeWhere((entry) => _isIn(gone, entry));
    await _changed();
  }

  /// Looks which files are there and how large they are now.
  Future<void> refresh() async {
    if (!_entries.any(DeviceStorage.holds)) return;
    final sizes = <String, int>{};
    final missing = <String>{};
    for (final entry in _entries.where(DeviceStorage.holds).toList()) {
      final stat = await FileStat.stat(DeviceStorage.pathOf(entry));
      if (stat.type == FileSystemEntityType.notFound) {
        missing.add(entry.uri);
      } else {
        sizes[entry.uri] = stat.size;
      }
    }
    _missing = missing;
    _entries = [
      for (final entry in _entries)
        if (entry.isFolder || !sizes.containsKey(entry.uri))
          entry
        else
          FolderEntry(
            uri: entry.uri,
            name: entry.name,
            isFolder: false,
            size: sizes[entry.uri]!,
            modified: entry.modified,
          ),
    ];
    notifyListeners();
  }

  static bool _isIn(FolderEntry outer, FolderEntry entry) {
    if (entry.uri == outer.uri) return true;
    if (!outer.isFolder) return false;
    // The address of a folder on the device ends with "/" already.
    final start = outer.uri.endsWith('/') ? outer.uri : '${outer.uri}%2F';
    return entry.uri.startsWith(start);
  }

  bool _isCopy(FolderEntry entry) =>
      _copies != null && entry.uri.startsWith(_copies!.uri.toString());

  Future<String> _copy(LocalFile file) async {
    final copies = _copies;
    if (copies == null) return Uri.file(file.path).toString();
    await copies.create(recursive: true);
    // The name comes from another app, so it is not used in the path.
    final id = DateTime.now().microsecondsSinceEpoch;
    final copy = await File(file.path).copy('${copies.path}/$id');
    return copy.uri.toString();
  }

  // --- The file with the list ---

  Future<File> _index() async =>
      File('${(await _parent!()).path}/favorites.json');

  Future<void> _load() async {
    final directory = await _parent!();
    final copies = _copies = Directory('${directory.path}/favorites');
    final index = await _index();
    if (await index.exists()) {
      _entries = [
        for (final item in jsonDecode(await index.readAsString()) as List)
          FolderEntry(
            uri: movedWithApp(item['uri'] as String, directory.path),
            name: item['name'] as String,
            isFolder: item['isFolder'] as bool,
            size: item['size'] as int,
          ),
      ];
    }
    if (!await copies.exists()) return;
    final used = {for (final entry in _entries) entry.uri};
    await for (final copy in copies.list()) {
      if (!used.contains(copy.uri.toString())) await copy.delete();
    }
  }

  Future<void> _changed() {
    notifyListeners();
    if (_parent == null) return Future.value();
    final text = jsonEncode([
      for (final entry in _entries)
        {
          'uri': entry.uri,
          'name': entry.name,
          'isFolder': entry.isFolder,
          'size': entry.size,
        },
    ]);
    // One after another, and through a second file, so that closing the app
    // in the middle does not leave half of the list.
    return _saving = _saving.catchError((_) {}).then((_) async {
      final index = await _index();
      final draft = File('${index.path}.new');
      await draft.writeAsString(text);
      await draft.rename(index.path);
    });
  }
}

class FavoritesScope extends InheritedNotifier<Favorites> {
  const FavoritesScope({
    super.key,
    required Favorites favorites,
    required super.child,
  }) : super(notifier: favorites);

  static Favorites of(BuildContext context) => maybeOf(context)!;

  static Favorites? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<FavoritesScope>()?.notifier;
}

const favoriteColor = Color(0xFFD9A441);

String favoriteLabel(AppLocalizations l10n, {required bool isFavorite}) =>
    isFavorite ? l10n.removeFavorite : l10n.addFavorite;

/// Adds the star to [file] or takes it away.
Future<void> toggleFavorite(BuildContext context, LocalFile file) async {
  final favorites = FavoritesScope.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final l10n = context.l10n;
  final entry = favorites.entryOf(file);
  try {
    entry == null
        ? await favorites.addFile(file)
        : await favorites.remove(entry);
  } catch (_) {
    messenger.showSnackBar(SnackBar(content: Text(l10n.cannotChangeFavorites)));
  }
}
