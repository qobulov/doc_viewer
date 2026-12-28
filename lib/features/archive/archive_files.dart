import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../../shared/platform.dart';
import '../file_manager/folder_entry.dart';
import '../file_manager/local_file.dart';

typedef ArchiveEntry = ({
  int index,
  String path,
  bool isFolder,

  /// -1 when the archive does not tell.
  int size,
  int modified,
  bool isLocked,

  /// Listed by the reader for passwords; the indexes of the two can differ.
  bool isProtected,
});

/// The password is missing or wrong.
class ArchivePasswordException implements Exception {}

/// iOS cannot open this kind, with or without the password.
class ArchiveNotSupportedException implements Exception {}

/// Reads ZIP, RAR, 7Z, TAR, ISO and others with the code of the platform.
abstract final class ArchiveFiles {
  static const _channel = MethodChannel('doc_viewer/archive');

  /// Files taken out of archives. Emptied when the app starts: another app may
  /// still read a file that was shared.
  static final Future<Directory> _directory = () async {
    final directory = Directory(
      '${(await getTemporaryDirectory()).path}/archive_files',
    );
    if (await directory.exists()) await directory.delete(recursive: true);
    return directory.create(recursive: true);
  }();
  static int _next = 0;

  /// Needs the [password] only when the names of the files are protected too.
  static Future<List<ArchiveEntry>> list(
    String archive, {
    String? password,
  }) async => [
    for (final item
        in await _passwordErrors(
              () => _channel.invokeListMethod<Map<Object?, Object?>>('list', {
                'archive': archive,
                'password': password,
              }),
            ) ??
            const <Map<Object?, Object?>>[])
      (
        index: item['index']! as int,
        path: item['path']! as String,
        isFolder: item['isFolder']! as bool,
        size: item['size']! as int,
        modified: item['modified']! as int,
        isLocked: item['isLocked']! as bool,
        isProtected: item['isProtected']! as bool,
      ),
  ];

  static Future<T> _passwordErrors<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on PlatformException catch (error) {
      throw switch (error.code) {
        'password' => ArchivePasswordException(),
        'protected' => ArchiveNotSupportedException(),
        _ => error,
      };
    }
  }

  /// RAR and 7Z with a password need a reader that only Android has.
  static bool canUnpack(ArchiveEntry entry) => !(isIos && entry.isProtected);

  /// Unpacks everything into the new folder at [folder]. [onlyName] is for an
  /// archive of one file without a name.
  static Future<void> unpackAll(
    String archive, {
    required String folder,
    required String onlyName,
    String? password,
  }) => _passwordErrors(
    () => _channel.invokeMethod<void>('unpackAll', {
      'archive': archive,
      'folder': folder,
      'name': onlyName,
      'password': password,
    }),
  );

  /// Unpacks one file so that a viewer can show it.
  static Future<LocalFile> unpack(
    String archive,
    ArchiveEntry entry, {
    String? password,
  }) async {
    // The name comes from the archive, so it is not used in the path.
    final target = File('${(await _directory).path}/${_next++}');
    try {
      await _passwordErrors(
        () => _channel.invokeMethod<void>('unpack', {
          'archive': archive,
          'index': entry.index,
          'isProtected': entry.isProtected,
          'target': target.path,
          'password': password,
        }),
      );
    } catch (_) {
      if (await target.exists()) await target.delete();
      rethrow;
    }
    return LocalFile(
      // RAR has the signs of Windows between the folders.
      name: entry.path.replaceAll(r'\', '/').split('/').last,
      path: target.path,
      size: await target.length(),
    );
  }
}

/// The folders of an archive, made from the paths of its files. The addresses
/// of the entries are their paths; the top folder is ''.
class ArchiveTree {
  ArchiveTree(List<ArchiveEntry> entries) {
    for (final entry in entries) {
      final parts = [
        for (final part in entry.path.replaceAll(r'\', '/').split('/'))
          if (part.isNotEmpty && part != '.') part,
      ];
      if (parts.isEmpty) continue;
      final path = parts.join('/');
      if (entry.isFolder) {
        _addFolder(parts, entry.modified);
        continue;
      }
      _addFolder(parts.sublist(0, parts.length - 1), 0);
      _files[path] = entry;
      _folders[parts
          .sublist(0, parts.length - 1)
          .join('/')]![path] = FolderEntry(
        uri: path,
        name: parts.last,
        isFolder: false,
        size: entry.size,
        modified: entry.modified,
      );
    }
  }

  final _files = <String, ArchiveEntry>{};
  final _folders = <String, Map<String, FolderEntry>>{'': {}};

  void _addFolder(List<String> parts, int modified) {
    var parent = '';
    for (final (index, name) in parts.indexed) {
      final path = parent.isEmpty ? name : '$parent/$name';
      final isLast = index == parts.length - 1;
      if (!_folders.containsKey(path) || (isLast && modified > 0)) {
        _folders[path] ??= {};
        _folders[parent]![path] = FolderEntry(
          uri: path,
          name: name,
          isFolder: true,
          modified: isLast ? modified : 0,
        );
      }
      parent = path;
    }
  }

  int get fileCount => _files.length;

  bool get canUnpackAll => _files.values.every(ArchiveFiles.canUnpack);

  bool get hasLocked => _files.values.any((file) => file.isLocked);

  List<FolderEntry> entriesOf(String folder) =>
      sortEntries([...?_folders[folder]?.values], SortField.name);

  ArchiveEntry file(FolderEntry entry) => _files[entry.uri]!;
}
