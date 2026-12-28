import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import 'text_lines.dart';

// Not in the state: the isolate would try to take the web view along.
Future<String> _readHtml(String path, {required bool isPicture}) =>
    Isolate.run(() async {
      final bytes = await File(path).readAsBytes();
      return isPicture
          ? '<body style="margin:0;height:100vh;display:flex">'
                '<img style="margin:auto;max-width:100%;max-height:100%" '
                'src="data:image/svg+xml;base64,${base64.encode(bytes)}">'
          : decodeText(bytes);
    });

/// An HTML file as a browser shows it. The app has no internet access, so only
/// what is inside of the file appears, and its scripts can send nothing.
class HtmlPage extends StatefulWidget {
  const HtmlPage({
    super.key,
    required this.path,
    required this.onLink,
    this.isPicture = false,
  });

  final String path;

  /// An SVG file.
  final bool isPicture;
  final ValueChanged<String> onLink;

  @override
  State<HtmlPage> createState() => _HtmlPageState();
}

class _HtmlPageState extends State<HtmlPage> {
  final _page = WebViewController();
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final platform = _page.platform;
    if (platform is AndroidWebViewController) {
      // The page must not read other files of the device.
      await platform.setAllowFileAccess(false);
      await platform.setAllowContentAccess(false);
    }
    await _page.setJavaScriptMode(JavaScriptMode.unrestricted);
    await _page.setNavigationDelegate(
      NavigationDelegate(
        onNavigationRequest: _onLink,
        onPageFinished: (_) {
          if (mounted) setState(() => _isLoading = false);
        },
      ),
    );
    final html = await _readHtml(widget.path, isPicture: widget.isPicture);
    if (mounted) await _page.loadHtmlString(html);
  }

  NavigationDecision _onLink(NavigationRequest request) {
    // A place on the same page.
    if (request.url.startsWith('about:blank')) {
      return NavigationDecision.navigate;
    }
    if (request.isMainFrame) widget.onLink(request.url);
    return NavigationDecision.prevent;
  }

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      WebViewWidget(controller: _page),
      if (_isLoading) const LinearProgressIndicator(),
    ],
  );
}
