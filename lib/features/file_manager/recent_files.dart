import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../../shared/app_folder.dart';
import '../../shared/kept_values.dart';
import 'local_file.dart';

/// The documents opened last, newest first. They stay after the app is closed.
///
/// Access to a file from another app ends soon, so a copy is kept in the cache,
/// where Android may remove it when the storage is full.
class RecentFiles {
  RecentFiles({this._parent = getTemporaryDirectory});

  static const maxFiles = 30;
  static const maxBytes = 500 * 1024 * 1024;

  final Future<Directory> Function() _parent;
  late final Directory _directory;
  late final Future<void> _loaded = _load();
  List<LocalFile> _files = [];
  Future<void> _saving = Future.value();

  /// The copy that a viewer works with. It is not deleted under the viewer; if
  /// it is not in the list any more, [closed] deletes it.
  String? _opened;

  File get _index => File('${_directory.path}/index.json');

  Future<List<LocalFile>> all() async {
    await _loaded;
    return [..._files];
  }

  /// Puts [file] first and returns it with the path of the kept copy and the
  /// page where the user stopped.
  Future<LocalFile> add(LocalFile file) async {
    // Keeping a file moves it.
    if (file.isOriginal) return file;
    await _loaded;
    final old = _files.where(file.isSameDocument).firstOrNull;
    final kept = file.path == old?.path
        ? old!
        : file.copyWith(path: await _keep(file.path), page: old?.page);
    if (old != null && old.path != kept.path) await _delete(old);
    _files = [kept, ..._files.where((other) => !file.isSameDocument(other))];
    await _dropOldest();
    await _save();
    _opened = kept.path;
    return kept;
  }

  /// No viewer needs its copy now.
  Future<void> closed() async {
    final path = _opened;
    _opened = null;
    if (path == null || _files.any((file) => file.path == path)) return;
    await _deleteAt(path);
  }

  Future<void> remove(LocalFile file) async {
    await _loaded;
    _files.removeWhere(file.isSameDocument);
    await _delete(file);
    await _save();
  }

  Future<void> clear() async {
    await _loaded;
    KeptValues.instance.forgetPlaces();
    final files = _files;
    _files = [];
    await _save();
    for (final file in files) {
      await _delete(file);
    }
  }

  Future<void> savePage(LocalFile file, int page) async {
    final index = _files.indexWhere(file.isSameDocument);
    if (index < 0 || _files[index].page == page) return;
    _files[index] = _files[index].copyWith(page: page);
    await _save();
  }

  Future<void> _load() async {
    _directory = Directory('${(await _parent()).path}/recent');
    await _directory.create(recursive: true);
    final paths = {await for (final entity in _directory.list()) entity.path};
    _files = [
      for (final file in await _readIndex())
        if (paths.remove(file.path)) file,
    ];
    paths.remove(_index.path);
    for (final path in paths) {
      await File(path).delete();
    }
  }

  Future<List<LocalFile>> _readIndex() async {
    try {
      return [
        for (final item in jsonDecode(await _index.readAsString()) as List)
          LocalFile(
            name: item['name'] as String,
            path: movedWithApp(item['path'] as String, _directory.path),
            size: item['size'] as int,
            page: item['page'] as int,
            uri: switch (item['uri']) {
              final String uri => movedWithApp(uri, _directory.path),
              _ => null,
            },
            modified: item['modified'] as int? ?? 0,
          ),
      ];
    } on FileSystemException {
      return []; // The first start.
    } on FormatException {
      return []; // Damaged; the app must still open.
    }
  }

  Future<void> _save() {
    final text = jsonEncode([
      for (final file in _files)
        {
          'name': file.name,
          'path': file.path,
          'size': file.size,
          'page': file.page,
          'uri': ?file.uri,
          'modified': file.modified,
        },
    ]);
    // One after another, and through a second file, so that closing the app
    // in the middle does not leave half of the list.
    return _saving = _saving.catchError((_) {}).then((_) async {
      final draft = File('${_index.path}.new');
      await draft.writeAsString(text);
      await draft.rename(_index.path);
    });
  }

  Future<String> _keep(String path) async {
    final id = DateTime.now().microsecondsSinceEpoch;
    final target = '${_directory.path}/$id';
    await File(path).rename(target);
    return target;
  }

  Future<void> _dropOldest() async {
    var bytes = 0;
    final kept = <LocalFile>[];
    for (final file in _files) {
      // The file being opened stays, however large it is, and a very large one
      // does not push out the others.
      if (kept.isEmpty) {
        kept.add(file);
        if (file.size <= maxBytes) bytes += file.size;
      } else if (kept.length < maxFiles && bytes + file.size <= maxBytes) {
        bytes += file.size;
        kept.add(file);
      } else {
        await _delete(file);
      }
    }
    _files = kept;
  }

  Future<void> _delete(LocalFile file) async {
    if (file.path != _opened) await _deleteAt(file.path);
  }

  Future<void> _deleteAt(String path) async {
    final copy = File(path);
    if (await copy.exists()) await copy.delete();
  }
}
