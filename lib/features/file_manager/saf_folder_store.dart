import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:saf_stream/saf_stream.dart';
import 'package:saf_util/saf_util.dart';

import '../viewer/text_lines.dart' show isTextFile;
import 'device_storage.dart';
import 'folder_entry.dart';
import 'folder_store.dart';
import 'local_file.dart';

/// Folders the user picks, through the Android Storage Access Framework, and
/// the whole storage when the user has allowed it.
class SafFolderStore implements FolderStore {
  final _device = const DeviceStorage();
  final _documents = SafUtil();
  final _streams = SafStream();
  var _nextLocalFile = 0;

  /// Files copied out for viewing, sharing or copying. Emptied when the app
  /// starts: another app may still read a file that was shared.
  late final Future<Directory> _localFiles = _emptyLocalFiles();

  Future<Directory> _emptyLocalFiles() async {
    final directory = Directory(
      '${(await getTemporaryDirectory()).path}/folder_files',
    );
    if (await directory.exists()) await directory.delete(recursive: true);
    return directory.create(recursive: true);
  }

  // The name comes from another app, so it is not used in the path.
  Future<String> _newLocalPath() async =>
      '${(await _localFiles).path}/${_nextLocalFile++}';

  @override
  Future<DeviceFolders> deviceFolders() async {
    final isAllowed = await _device.isAllowed();
    return (
      folders: isAllowed == true
          ? await _device.volumes()
          : const <FolderEntry>[],
      canAsk: isAllowed == false,
    );
  }

  @override
  Future<void> askForDevice() => _device.openSettings();

  // --- Folders the user has added ---

  Future<File> _savedFoldersFile() async =>
      File('${(await getApplicationSupportDirectory()).path}/folders.json');

  @override
  Future<List<FolderEntry>> savedFolders() async {
    final file = await _savedFoldersFile();
    if (!await file.exists()) return [];
    var folders = const <FolderEntry>[];
    try {
      folders = [
        for (final item in jsonDecode(await file.readAsString()) as List)
          FolderEntry(
            uri: item['uri'] as String,
            name: item['name'] as String,
            isFolder: true,
          ),
      ];
    } on FormatException {
      // Damaged; the user can add the folders again.
    }
    final allowed = <FolderEntry>[];
    for (final folder in folders) {
      if (await _documents.hasPersistedPermission(folder.uri)) {
        allowed.add(folder);
      }
    }
    return allowed;
  }

  Future<void> _save(List<FolderEntry> folders) async {
    final file = await _savedFoldersFile();
    // Through a second file, so that closing the app does not leave half of it.
    final draft = File('${file.path}.new');
    await draft.writeAsString(
      jsonEncode([
        for (final folder in folders) {'uri': folder.uri, 'name': folder.name},
      ]),
    );
    await draft.rename(file.path);
  }

  @override
  Future<FolderEntry?> addFolder() async {
    final picked = await _documents.pickDirectory(
      writePermission: true,
      persistablePermission: true,
    );
    if (picked == null) return null;
    final folder = _entry(picked);
    final others = (await savedFolders()).where((f) => f.uri != folder.uri);
    await _save([...others, folder]);
    return folder;
  }

  @override
  Future<void> forgetFolder(FolderEntry folder) async {
    final others = (await savedFolders()).where((f) => f.uri != folder.uri);
    await _save([...others]);
    await _documents.releasePersistedPermission(folder.uri, write: true);
  }

  // --- Files in them ---

  FolderEntry _entry(SafDocumentFile file) => FolderEntry(
    uri: file.uri,
    name: file.name,
    isFolder: file.isDir,
    size: file.length < 0 ? 0 : file.length,
    modified: file.lastModified,
  );

  // Files in the storage of the device have a path and need no plugin.

  @override
  Future<List<FolderEntry>> list(FolderEntry folder) async =>
      DeviceStorage.holds(folder)
      ? DeviceStorage.list(folder)
      : [for (final file in await _documents.list(folder.uri)) _entry(file)];

  @override
  Future<void> rename(FolderEntry entry, String newName) =>
      DeviceStorage.holds(entry)
      ? DeviceStorage.rename(entry, newName)
      : _documents.rename(entry.uri, entry.isFolder, newName);

  @override
  Future<void> delete(FolderEntry entry) async {
    if (DeviceStorage.holds(entry)) return DeviceStorage.delete(entry);
    await _documents.delete(entry.uri, entry.isFolder);
    // The plugin does not report a refused delete.
    if (await _documents.exists(entry.uri, entry.isFolder)) {
      throw FileSystemException('Not deleted', entry.name);
    }
  }

  @override
  Future<void> newFolder(FolderEntry parent, String name) =>
      _newFolder(parent, name);

  Future<String> _nameIn(FolderEntry destination, FolderEntry entry) async {
    if (entry.isFolder && isInside(destination.uri, entry.uri)) {
      throw ArgumentError('A folder cannot be put into itself');
    }
    final taken = (await list(destination)).map((other) => other.name);
    return freeName(entry.name, taken, isFolder: entry.isFolder);
  }

  @override
  Future<void> copy(
    FolderEntry entry,
    FolderEntry destination,
    Stop stop,
  ) async {
    final name = await _nameIn(destination, entry);
    try {
      entry.isFolder
          ? await _copyFolder(entry, destination, name, stop)
          : await _copyFile(entry, destination, name);
      stop.check();
    } catch (_) {
      await _removePart(destination, name);
      rethrow;
    }
  }

  /// Half of a file under its usual name would look like the whole file. The
  /// name was free before, so it belongs to the copy.
  Future<void> _removePart(FolderEntry destination, String name) async {
    try {
      for (final entry in await list(destination)) {
        if (entry.name == name) await delete(entry);
      }
    } catch (_) {
      // The error of the copy is the one to tell.
    }
  }

  @override
  Future<void> move(
    FolderEntry entry,
    FolderEntry destination,
    Stop stop,
  ) async {
    if (DeviceStorage.holds(entry) && DeviceStorage.holds(destination)) {
      final name = await _nameIn(destination, entry);
      try {
        return await DeviceStorage.moveTo(entry, destination, name);
      } on FileSystemException {
        // The other one is on a memory card.
      }
    }
    await copy(entry, destination, stop);
    await delete(entry);
  }

  Future<FolderEntry> _newFolder(FolderEntry parent, String name) async =>
      DeviceStorage.holds(parent)
      ? DeviceStorage.addFolder(parent, name)
      : _entry(await _documents.mkdirp(parent.uri, [name]));

  Future<void> _copyFolder(
    FolderEntry source,
    FolderEntry parent,
    String name,
    Stop stop,
  ) async {
    // Read first: the new folder may lie in the same one.
    final children = await list(source);
    final target = await _newFolder(parent, name);
    for (final child in children) {
      stop.check();
      child.isFolder
          ? await _copyFolder(child, target, child.name, stop)
          : await _copyFile(child, target, child.name);
    }
  }

  Future<void> _copyFile(
    FolderEntry source,
    FolderEntry parent,
    String name,
  ) async {
    if (DeviceStorage.holds(parent)) {
      return _copyOut(source, '${DeviceStorage.pathOf(parent)}/$name');
    }
    // Through a local file: not every storage provider can copy by itself.
    final local = File(await _newLocalPath());
    try {
      await _copyOut(source, local.path);
      // With any other type Android may add a second extension to the name.
      const type = 'application/octet-stream';
      await _streams.pasteLocalFile(local.path, parent.uri, name, type);
    } finally {
      if (await local.exists()) await local.delete();
    }
  }

  Future<void> _copyOut(FolderEntry file, String path) async {
    if (DeviceStorage.holds(file)) {
      await File(DeviceStorage.pathOf(file)).copy(path);
    } else {
      await _streams.copyToLocalFile(file.uri, path);
    }
  }

  @override
  Future<LocalFile> openLocally(FolderEntry file) async {
    if (DeviceStorage.holds(file) && file.category.isOnlyRead) {
      final path = DeviceStorage.pathOf(file);
      // A text without a known ending can be changed, so it needs a copy.
      final isText = file.category == FileCategory.other && isTextFile(path);
      if (!isText) {
        return LocalFile(
          name: file.name,
          path: path,
          size: file.size,
          uri: file.uri,
          modified: file.modified,
          isOriginal: true,
        );
      }
    }
    final path = await _newLocalPath();
    await _copyOut(file, path);
    return LocalFile(
      name: file.name,
      path: path,
      // The folder may have been read before the file was changed.
      size: await File(path).length(),
      uri: file.uri,
      modified: file.modified,
    );
  }
}
