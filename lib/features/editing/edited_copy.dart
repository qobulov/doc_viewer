import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../../shared/save_files.dart';
import '../file_manager/folder_entry.dart';
import '../file_manager/local_file.dart';
import '../file_manager/recent_files.dart';
import 'save_dialogs.dart';

/// The original is as it was before; the edited document is in the recent files.
class NotReplacedException implements Exception {}

/// Keeps the document that [write] puts at the given path in [recent], as a new
/// copy or in place of [file].
Future<LocalFile> saveEdited({
  required LocalFile file,
  required Future<void> Function(String target) write,
  required RecentFiles recent,
  required SaveChoice choice,
}) async {
  final directory = await getTemporaryDirectory();
  final id = DateTime.now().microsecondsSinceEpoch;
  final target = File('${directory.path}/edited_$id');
  try {
    await write(target.path);
    final edited = file.copyWith(
      path: target.path,
      size: await target.length(),
    );
    return choice == SaveChoice.replace
        ? await _replace(file, edited, recent)
        : await _addCopy(edited, recent);
  } finally {
    if (await target.exists()) await target.delete();
  }
}

Future<LocalFile> _replace(
  LocalFile original,
  LocalFile edited,
  RecentFiles recent,
) async {
  try {
    await replaceOriginal(edited.path, original.uri!);
  } catch (_) {
    await _addCopy(edited, recent);
    throw NotReplacedException();
  }
  final modified = await modifiedOf(original.uri!);
  return recent.add(edited.copyWith(modified: modified ?? 0));
}

Future<LocalFile> _addCopy(LocalFile edited, RecentFiles recent) async {
  final taken = [for (final other in await recent.all()) other.name];
  return recent.add(
    LocalFile(
      name: copyName(edited.name, taken),
      path: edited.path,
      size: edited.size,
      page: edited.page,
    ),
  );
}

/// A copy of "plan (1).pdf" is "plan (2).pdf" and not "plan (1) (1).pdf".
String copyName(String name, Iterable<String> taken) {
  final original = name.replaceFirst(RegExp(r' \(\d{1,2}\)(?=\.\w+$)'), '');
  return freeName(original, [...taken, name, original], isFolder: false);
}
