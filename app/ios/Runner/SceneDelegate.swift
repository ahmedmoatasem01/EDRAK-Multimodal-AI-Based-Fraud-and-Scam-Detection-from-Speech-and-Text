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
    // Not from a storyboard: that would start a second engine next to the one of the app.
    if let scene = scene as? UIWindowScene, let app = UIApplication.shared.delegate as? AppDelegate {
      let window = UIWindow(windowScene: scene)
      window.rootViewController = FlutterViewController(engine: app.engine, nibName: nil, bundle: nil)
      self.window = window
      window.makeKeyAndVisible()
    }
    super.scene(scene, willConnectTo: session, options: connectionOptions)
  }
}
