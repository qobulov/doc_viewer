import 'dart:async';

import 'package:doc_viewer/features/file_manager/folder_entry.dart';
import 'package:doc_viewer/features/file_manager/folder_store.dart';
import 'package:doc_viewer/features/file_manager/local_file.dart';

FolderEntry folder(String path) => FolderEntry(
  uri: 'content://x/document/${Uri.encodeComponent('primary:$path')}',
  name: path.split('/').last,
  isFolder: true,
);

FolderEntry entry(String name, {int size = 1, int modified = 0}) => FolderEntry(
  uri: 'content://x/document/$name',
  name: name,
  isFolder: false,
  size: size,
  modified: modified,
);

/// One saved folder, "Books", with [files] in it.
class FakeFolderStore implements FolderStore {
  FakeFolderStore([List<FolderEntry> files = const []]) : files = [...files];

  final List<FolderEntry> files;
  final List<FolderEntry> saved = [folder('Books')];
  final List<String> copied = [];
  final Set<String> locked = {};
  bool unreadable = false;
  int reads = 0;
  DeviceFolders device = (folders: const [], canAsk: false);

  @override
  Future<DeviceFolders> deviceFolders() async => device;

  @override
  Future<void> askForDevice() async =>
      device = (folders: [folder('Tablet')], canAsk: false);

  @override
  Future<List<FolderEntry>> savedFolders() async => [...saved];

  @override
  Future<FolderEntry?> addFolder() async {
    saved.add(folder('Photos'));
    return saved.last;
  }

  @override
  Future<void> forgetFolder(FolderEntry folder) async =>
      saved.removeWhere((other) => other.uri == folder.uri);

  @override
  Future<List<FolderEntry>> list(FolderEntry folder) async {
    reads++;
    return unreadable ? throw Exception('gone') : [...files];
  }

  @override
  Future<void> rename(FolderEntry file, String newName) async {
    files[files.indexOf(file)] = entry(newName);
  }

  @override
  Future<void> delete(FolderEntry file) async {
    if (locked.contains(file.name)) throw Exception('locked');
    files.remove(file);
  }

  @override
  Future<void> newFolder(FolderEntry parent, String name) async =>
      files.add(folder(name));

  /// Holds a copy back until the test completes it.
  Completer<void>? holding;

  @override
  Future<void> copy(
    FolderEntry file,
    FolderEntry destination,
    Stop stop,
  ) async {
    await holding?.future;
    stop.check();
    if (locked.contains(file.name)) throw Exception('locked');
    copied.add('${file.name} -> ${destination.name}');
  }

  @override
  Future<void> move(
    FolderEntry file,
    FolderEntry destination,
    Stop stop,
  ) async {
    copied.add('${file.name} => ${destination.name}');
    files.remove(file);
  }

  @override
  Future<LocalFile> openLocally(FolderEntry file) async => LocalFile(
    name: file.name,
    path: '/none',
    size: file.size,
    uri: file.uri,
    modified: 1000,
  );
}
