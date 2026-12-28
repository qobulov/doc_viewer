import 'package:flutter/services.dart';

import 'local_file.dart';

/// Files that another app, for example Telegram, asks this app to open.
class IncomingFiles {
  static const _channel = MethodChannel('doc_viewer/incoming');

  /// Calls [onArrival] when a file comes while the app is already running.
  void listen(VoidCallback onArrival) =>
      _channel.setMethodCallHandler((_) async => onArrival());

  /// The waiting file, once; null when there is none.
  Future<LocalFile?> take() async {
    final file = await _channel.invokeMapMethod<String, Object?>('take');
    if (file == null) return null;
    return LocalFile(
      name: file['name'] as String,
      path: file['path'] as String,
      size: file['size'] as int,
    );
  }

  /// Shows the app that sent the file again.
  Future<void> returnToSender() => _channel.invokeMethod('returnToSender');
}
