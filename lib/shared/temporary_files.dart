import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Copies made for viewing, sharing and saving. Only the last run of the app
/// needed them; without this a copy of a film would stay until the next one.
Future<void> clearTemporaryFiles({
  Future<Directory> Function() parent = getTemporaryDirectory,
}) async {
  const folders = {'folder_files', 'archive_files', 'small_pictures'};
  final leftover = RegExp(r'^(edited_\d+|before.*\.tmp)$');
  try {
    await for (final entity in (await parent()).list()) {
      final name = entity.uri.pathSegments.lastWhere((part) => part.isNotEmpty);
      if (folders.contains(name) || leftover.hasMatch(name)) {
        await entity.delete(recursive: true);
      }
    }
  } on Object {
    // They only take space; the app must still open.
  }
}
