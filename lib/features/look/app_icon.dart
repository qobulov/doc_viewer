import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'look.dart';

/// Gives the launcher the logo of the day. It is done when the user leaves the
/// app: a launcher may blink while the icon changes.
class AppIcon with WidgetsBindingObserver {
  AppIcon._();

  static const _channel = MethodChannel('doc_viewer/look');

  static void keepUpToDate() =>
      WidgetsBinding.instance.addObserver(AppIcon._());

  /// Whether another app has started this one to show a file.
  static Future<bool> hasFile() async {
    try {
      return await _channel.invokeMethod<bool>('hasFile') ?? false;
    } on Exception {
      return false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) unawaited(_show());
  }

  Future<void> _show() async {
    try {
      await _channel.invokeMethod<void>(
        'show',
        occasionOn(DateTime.now()).look.id,
      );
    } on Exception {
      // The old icon stays.
    }
  }
}
