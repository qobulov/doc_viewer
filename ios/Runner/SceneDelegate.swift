import Flutter
import UIKit

/// Hands files that another app asks to open to Dart.
class SceneDelegate: FlutterSceneDelegate {
  override func scene(
    _ scene: UIScene, willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    IncomingFiles.shared.add(connectionOptions.urlContexts)
    super.scene(scene, willConnectTo: session, options: connectionOptions)
  }

  override func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
    IncomingFiles.shared.add(URLContexts)
    super.scene(scene, openURLContexts: URLContexts)
  }
}
