import Flutter
import UIKit
import edrak_calls

class SceneDelegate: FlutterSceneDelegate {
  override func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    if let tap = connectionOptions.notificationResponse {
      PushPart.shared.tapped(tap)
    }
    super.scene(scene, willConnectTo: session, options: connectionOptions)
  }
}
