import AudioToolbox
import Flutter

/// The sound and the vibration of a new warning while the app is open. In silent mode there is no sound.
public final class WarningPart: NSObject, FlutterPlugin {
  /// The sound of a new message.
  private static let sound: SystemSoundID = 1007

  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "edrak_calls/warning", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(WarningPart(), channel: channel)
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard call.method == "give", let wanted = call.arguments as? [String: Bool] else {
      result(FlutterMethodNotImplemented)
      return
    }
    if wanted["vibrate"] == true { AudioServicesPlaySystemSound(kSystemSoundID_Vibrate) }
    if wanted["sound"] == true { AudioServicesPlaySystemSound(Self.sound) }
    result(nil)
  }
}
