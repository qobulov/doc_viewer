import 'package:flutter/services.dart';

import '../features/file_manager/local_file.dart';

const _channel = MethodChannel('doc_viewer/save');

/// Asks the user for a place; false when they cancel.
Future<bool> saveToPhone(LocalFile file) async =>
    await _channel.invokeMethod<bool>('saveAs', {
      'path': file.path,
      'name': file.name,
    }) ??
    false;

/// When the document at [uri] was changed last, in milliseconds; null when it is
/// not there any more and 0 when that is unknown.
Future<int?> modifiedOf(String uri) =>
    _channel.invokeMethod<int>('modified', {'uri': uri});

/// Whether two such times are known and different. Some storages only keep
/// seconds.
bool isOtherTime(int one, int other) =>
    one != 0 && other != 0 && one ~/ 1000 != other ~/ 1000;

/// Writes the file at [path] over the document at [uri] in the user's folder.
/// After an error the document is as it was.
Future<void> replaceOriginal(String path, String uri) =>
    _channel.invokeMethod('replace', {'path': path, 'uri': uri});
