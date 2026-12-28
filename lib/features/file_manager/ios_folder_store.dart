import 'package:flutter/services.dart';

import '../settings/app_info.dart';
import 'device_storage.dart';
import 'folder_entry.dart';
import 'folder_store.dart';
import 'saf_folder_store.dart';

/// The folder of the app in Files, and folders the user picks. All of them have
/// paths, so they are read and changed like the storage of an Android device.
class IosFolderStore extends SafFolderStore {
  static const _channel = MethodChannel('doc_viewer/folders');

  static FolderEntry _folder(Map<Object?, Object?> found) => FolderEntry(
    uri: Uri.directory(found['path']! as String).toString(),
    name: found['name'] as String? ?? appName,
    isFolder: true,
  );

  @override
  Future<DeviceFolders> deviceFolders() async => (
    folders: [_folder((await _channel.invokeMapMethod('own'))!)],
    canAsk: false,
  );

  @override
  Future<List<FolderEntry>> savedFolders() async => [
    for (final found
        in await _channel.invokeListMethod<Map<Object?, Object?>>('saved') ??
            const <Map<Object?, Object?>>[])
      _folder(found),
  ];

  @override
  Future<FolderEntry?> addFolder() async {
    final picked = await _channel.invokeMapMethod<Object?, Object?>('add');
    return picked == null ? null : _folder(picked);
  }

  @override
  Future<void> forgetFolder(FolderEntry folder) =>
      _channel.invokeMethod('forget', DeviceStorage.pathOf(folder));

  /// Files keeps what the user has deleted there in a folder of its own.
  @override
  Future<List<FolderEntry>> list(FolderEntry folder) async => [
    for (final entry in await super.list(folder))
      if (entry.name != '.Trash' && entry.name != '.DS_Store') entry,
  ];
}
