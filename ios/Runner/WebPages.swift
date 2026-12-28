import Flutter
import WebKit
import webview_flutter_wkwebview

/// Android gives this app no internet access at all. iOS has no such switch, so
/// the pages of documents are cut off here.
class WebPages {
  /// Pages themselves are refused in Dart; this is what they would load.
  private static let rules = """
    [{"trigger": {"url-filter": "^http"}, "action": {"type": "block"}},
     {"trigger": {"url-filter": "^ws"}, "action": {"type": "block"}},
     {"trigger": {"url-filter": "^ftp"}, "action": {"type": "block"}}]
    """
  /// Calls between browsers go past the rules.
  private static let noCalls = """
    for (const name of ['RTCPeerConnection', 'webkitRTCPeerConnection', 'WebTransport'])
      Object.defineProperty(window, name, {value: undefined});
    """

  private let registrar: FlutterPluginRegistrar

  init(_ registrar: FlutterPluginRegistrar) {
    self.registrar = registrar
    FlutterMethodChannel(name: "doc_viewer/web", binaryMessenger: registrar.messenger())
      .setMethodCallHandler { [unowned self] in handle($0, $1) }
  }

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    let values = call.arguments as? [String: Any] ?? [:]
    guard let id = values["id"] as? Int64,
      let page = FWFWebViewFlutterWKWebViewExternalAPI.webView(
        forIdentifier: id, withPluginRegistrar: registrar)
    else { return result(FlutterError(code: "web", message: "No such page", details: nil)) }
    switch call.method {
    case "cutOff": cutOff(page, result)
    case "zoom":
      page.pageZoom = CGFloat(values["percent"] as? Int ?? 100) / 100
      result(nil)
    default: result(FlutterMethodNotImplemented)
    }
  }

  private func cutOff(_ page: WKWebView, _ result: @escaping FlutterResult) {
    let content = page.configuration.userContentController
    WKContentRuleListStore.default().compileContentRuleList(
      forIdentifier: "offline", encodedContentRuleList: Self.rules
    ) { rules, error in
      guard let rules else {
        return result(
          FlutterError(code: "web", message: error?.localizedDescription, details: nil))
      }
      content.add(rules)
      content.addUserScript(
        WKUserScript(
          source: Self.noCalls, injectionTime: .atDocumentStart, forMainFrameOnly: false))
      result(nil)
    }
  }
}
