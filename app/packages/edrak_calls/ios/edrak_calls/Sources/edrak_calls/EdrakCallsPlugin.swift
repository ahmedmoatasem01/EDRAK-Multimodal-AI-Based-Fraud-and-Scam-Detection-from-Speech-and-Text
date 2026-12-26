import Flutter
import UIKit

public final class EdrakCallsPlugin: NSObject, FlutterPlugin {
  public static func register(with registrar: FlutterPluginRegistrar) {
    PushPart.shared.connect(to: registrar)
    CallPart.shared.connect(to: registrar)
    WarningPart.register(with: registrar)
  }
}
