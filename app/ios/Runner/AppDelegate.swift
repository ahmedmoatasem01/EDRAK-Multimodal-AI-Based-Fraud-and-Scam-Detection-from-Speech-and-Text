import Flutter
import UIKit
import UserNotifications
import edrak_calls

@main
@objc class AppDelegate: FlutterAppDelegate {
  /// One for the whole app, and it runs without a page too: a call can start the app on a locked phone, and then iOS
  /// opens no page.
  let engine = FlutterEngine(name: "edrak", project: nil, allowHeadlessExecution: true)

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Flutter hands the taps on notifications to its plugins. It must be set before the start is over.
    UNUserNotificationCenter.current().delegate = self as? UNUserNotificationCenterDelegate
    CallPart.shared.start()
    engine.run()
    GeneratedPluginRegistrant.register(with: engine)
    answerFiles(FlutterMethodChannel(name: "edrak/files", binaryMessenger: engine.binaryMessenger))
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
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
