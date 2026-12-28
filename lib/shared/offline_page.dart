import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'package:webview_flutter_wkwebview/webview_flutter_wkwebview.dart';

const _channel = MethodChannel('doc_viewer/web');

/// What a page of a document may not do, and the size of its letters.
extension OfflinePage on WebViewController {
  /// To be called before anything is loaded: a page must not send what it shows
  /// or read other files of the device. When this fails, nothing may be shown.
  Future<void> cutOff() async {
    switch (platform) {
      case final AndroidWebViewController android:
        // The internet is not allowed to the whole app there.
        await android.setAllowFileAccess(false);
        await android.setAllowContentAccess(false);
      case final WebKitWebViewController ios:
        await _channel.invokeMethod<void>('cutOff', {
          'id': ios.webViewIdentifier,
        });
    }
  }

  Future<void> setTextSize(int percent) async {
    switch (platform) {
      case final AndroidWebViewController android:
        await android.setTextZoom(percent);
      case final WebKitWebViewController ios:
        await _channel.invokeMethod<void>('zoom', {
          'id': ios.webViewIdentifier,
          'percent': percent,
        });
    }
  }
}
