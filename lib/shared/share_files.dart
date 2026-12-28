import 'package:flutter/services.dart';

import '../features/file_manager/local_file.dart';

const _channel = MethodChannel('doc_viewer/share');

/// Opens the Android share sheet. The files are not copied, so a large one
/// does not make the app wait.
Future<void> shareFiles(List<LocalFile> files) =>
    _channel.invokeMethod('share', [
      for (final file in files) {'path': file.path, 'name': file.name},
    ]);

/// Opens the Android share sheet with the text itself, not with a file.
Future<void> shareText(String text) => _channel.invokeMethod('shareText', text);
