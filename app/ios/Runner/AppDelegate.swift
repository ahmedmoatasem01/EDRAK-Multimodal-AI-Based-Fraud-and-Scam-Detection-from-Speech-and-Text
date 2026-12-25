import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Flutter hands the taps on notifications to its plugins. It must be set before the start is over.
    UNUserNotificationCenter.current().delegate = self as? UNUserNotificationCenterDelegate
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    answerFiles(FlutterMethodChannel(
      name: "edrak/files",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()))
  }

  /// The folder with the chats stays out of iCloud and out of backups on a computer (plan, task 5.2).
  private func answerFiles(_ channel: FlutterMethodChannel) {
    channel.setMethodCallHandler { call, result in
      guard call.method == "keepOutOfBackups", let path = call.arguments as? String else {
        result(FlutterMethodNotImplemented)
        return
      }
      var folder = URL(fileURLWithPath: path, isDirectory: true)
      var values = URLResourceValues()
      values.isExcludedFromBackup = true
      do {
        try folder.setResourceValues(values)
        result(nil)
      } catch {
        result(FlutterError(code: "not_excluded", message: nil, details: nil))
      }
    }
  }
}
