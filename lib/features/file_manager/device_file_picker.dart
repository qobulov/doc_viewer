import 'package:file_picker/file_picker.dart';

import 'local_file.dart';

typedef FilePick = Future<LocalFile?> Function();

/// Opens the Android system picker; null when the user cancels.
Future<LocalFile?> pickDeviceFile() async {
  final picked = await FilePicker.pickFile();
  if (picked == null) return null;
  final path = picked.path;
  if (path == null) throw const FormatException('The file has no local path');
  return LocalFile(
    name: picked.name,
    path: path,
    size: await picked.length() ?? 0,
  );
}
