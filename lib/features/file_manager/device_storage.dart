import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'folder_entry.dart';

/// The whole storage of the device and its memory cards. Android gives it only
/// after the user has turned on "All files access" in the settings.
class DeviceStorage {
  const DeviceStorage();

  static const _channel = MethodChannel('doc_viewer/storage');

  /// Null when this Android has no such access.
  Future<bool?> isAllowed() => _channel.invokeMethod<bool>('isAllowed');

  /// Opens the page of this app in the settings.
  Future<void> openSettings() => _channel.invokeMethod('openSettings');

  Future<List<FolderEntry>> volumes() async => [
    for (final volume
        in await _channel.invokeListMethod<Map<Object?, Object?>>('volumes') ??
            const <Map<Object?, Object?>>[])
      FolderEntry(
        uri: Uri.directory(volume['path']! as String).toString(),
        name: volume['name']! as String,
        isFolder: true,
      ),
  ];

  /// Grows when the app writes files outside of the folder screens.
  static final changes = ValueNotifier(0);

  /// The folder for files without a place of their own.
  static const downloads = '/storage/emulated/0/Download';

  static bool holds(FolderEntry entry) => entry.uri.startsWith('file:');

  static String pathOf(FolderEntry entry) {
    final path = Uri.parse(entry.uri).toFilePath();
    return path.length > 1 && path.endsWith('/')
        ? path.substring(0, path.length - 1)
        : path;
  }

  static Future<List<FolderEntry>> list(FolderEntry folder) {
    final path = pathOf(folder);
    return Isolate.run(() => _list(path));
  }

  static List<FolderEntry> _list(String path) {
    final entries = <FolderEntry>[];
    for (final entity in Directory(path).listSync()) {
      final stat = entity.statSync();
      final isFolder = stat.type == FileSystemEntityType.directory;
      entries.add(
        FolderEntry(
          uri: (isFolder ? Uri.directory(entity.path) : Uri.file(entity.path))
              .toString(),
          name: entity.path.substring(entity.path.lastIndexOf('/') + 1),
          isFolder: isFolder,
          size: isFolder ? 0 : stat.size,
          modified: stat.modified.millisecondsSinceEpoch,
        ),
      );
    }
    return entries;
  }

  static Future<void> rename(FolderEntry entry, String newName) async {
    final path = pathOf(entry);
    final target = '${path.substring(0, path.lastIndexOf('/'))}/$newName';
    // Linux would write over the other file. The same name in other letter case
    // is the same file here.
    final isSame = path.toLowerCase() == target.toLowerCase();
    if (!isSame &&
        await FileSystemEntity.type(target) != FileSystemEntityType.notFound) {
      throw FileSystemException('The name is taken', target);
    }
    await _entity(entry).rename(target);
  }

  /// The [name] is free there. Fails when the folder is on another volume.
  static Future<void> moveTo(
    FolderEntry entry,
    FolderEntry destination,
    String name,
  ) => _entity(entry).rename('${pathOf(destination)}/$name');

  static Future<void> delete(FolderEntry entry) =>
      _entity(entry).delete(recursive: entry.isFolder);

  static FileSystemEntity _entity(FolderEntry entry) =>
      entry.isFolder ? Directory(pathOf(entry)) : File(pathOf(entry));

  static Future<FolderEntry> addFolder(FolderEntry parent, String name) async {
    final folder = Directory('${pathOf(parent)}/$name');
    await folder.create();
    return FolderEntry(
      uri: Uri.directory(folder.path).toString(),
      name: name,
      isFolder: true,
    );
  }
}
