import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  /// Kept here: the channels do not keep what answers them.
  private var parts: [AnyObject] = []

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let messenger = engineBridge.applicationRegistrar.messenger()
    IncomingFiles.shared.listen(on: messenger)
    parts = [
      FileSaving(messenger), FileSharing(messenger), PickedFolders(messenger),
      LargePictures(messenger), Archives(messenger), TextRecognition(messenger),
    ]
    // Only a plugin can ask another one for its web views.
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "WebPages") {
      parts.append(WebPages(registrar))
    }
    FlutterMethodChannel(name: "doc_viewer/screen", binaryMessenger: messenger)
      .setMethodCallHandler { call, result in
        UIApplication.shared.isIdleTimerDisabled = call.arguments as? Bool ?? false
        result(nil)
      }
    FlutterMethodChannel(name: "doc_viewer/look", binaryMessenger: messenger)
      .setMethodCallHandler { call, result in
        // iOS shows a message each time an icon changes, so ours stays the same.
        result(call.method == "hasFile" ? IncomingFiles.shared.hasFile : nil)
      }
  }
}
