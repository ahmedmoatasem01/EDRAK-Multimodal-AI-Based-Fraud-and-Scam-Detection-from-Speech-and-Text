import Flutter
import UIKit
import UserNotifications

/// The address of this iPhone for pushes, and the taps on them. A push holds only ids (plan, rule R5).
/// Firebase is linked into the app, but never started on an iPhone.
public final class PushPart: NSObject, FlutterPlugin {
  public static let shared = PushPart()

  private var channel: FlutterMethodChannel?
  /// The chat of a tap that came before the Dart side asked.
  private var waiting: String?
  private var asked = false
  /// iOS can tell of the tap that started the app in two ways.
  private var lastTap: String?

  public static func register(with registrar: FlutterPluginRegistrar) {
    shared.connect(to: registrar)
  }

  func connect(to registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "edrak_calls/push", binaryMessenger: registrar.messenger())
    self.channel = channel
    asked = false
    registrar.addMethodCallDelegate(self, channel: channel)
    registrar.addApplicationDelegate(self)
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "first":
      asked = true
      result(waiting)
      waiting = nil
    case "start":
      UIApplication.shared.registerForRemoteNotifications()
      result(nil)
    case "stop":
      UIApplication.shared.unregisterForRemoteNotifications()
      result(nil)
    case "clear":
      UNUserNotificationCenter.current().removeAllDeliveredNotifications()
      result(nil)
    case "show":
      if let what = call.arguments as? [String: String], let chat = what["conversation_id"], let line = what["line"] {
        show(line, about: chat)
      }
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  /// The app is not on the screen, but it runs, as during a call. Then no push comes.
  private func show(_ line: String, about chat: String) {
    let content = UNMutableNotificationContent()
    content.title = line
    content.sound = .default
    content.userInfo = ["conversation_id": chat]
    // The name that the server gives the push about this chat, so there is one line for each chat.
    UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: chat, content: content, trigger: nil))
  }

  /// Also called by the scene of the app, which gets the tap that started it.
  public func tapped(_ response: UNNotificationResponse) {
    let request = response.notification.request
    // All lines about one chat have the same name, so the time belongs to it.
    let tap = "\(request.identifier) \(response.notification.date.timeIntervalSince1970)"
    guard tap != lastTap, let chat = Self.chat(of: request) else { return }
    lastTap = tap
    if asked {
      channel?.invokeMethod("tapped", arguments: chat)
    } else {
      waiting = chat
    }
  }

  /// Nil when the notification is not one of ours.
  private static func chat(of request: UNNotificationRequest) -> String? {
    // Without a trigger: the app itself showed it.
    guard request.trigger == nil || request.trigger is UNPushNotificationTrigger else { return nil }
    return request.content.userInfo["conversation_id"] as? String
  }

  // MARK: What iOS says

  public func application(
    _ application: UIApplication,
    didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
  ) {
    channel?.invokeMethod("address", arguments: deviceToken.map { String(format: "%02x", $0) }.joined())
  }

  public func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void
  ) {
    // Every part of the app is asked, and only one may answer.
    guard Self.chat(of: response.notification.request) != nil else { return }
    tapped(response)
    completionHandler()
  }

  /// The app is open: it gets the message itself.
  public func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    guard Self.chat(of: notification.request) != nil else { return }
    completionHandler([])
  }
}
