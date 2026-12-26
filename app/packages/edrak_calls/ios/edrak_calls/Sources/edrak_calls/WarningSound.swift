import AVFoundation
import AudioToolbox
import UIKit
import UserNotifications

/// What the person hears, feels and sees of a warning while they talk (plan, rule R4). An iPhone shows no page of ours
/// over the lock, so there it is a line that may break through a "Do not disturb". The card waits inside the app.
final class WarningSound {
  /// Height and seconds, as in `WarningSound.kt`. Zero is silence.
  private static let notes: [(Double, Double)] = [(880, 0.14), (0, 0.04), (1174.7, 0.2), (0, 0.16)]
  private static let rate = 48_000.0
  private static let line = "edrak-warning"

  /// Part of the sound that Apple gave to the call, so it comes out where the voice of the other person comes out.
  /// Kept, because a sound that nobody holds ends at once.
  private lazy var tone = try? AVAudioPlayer(data: Self.wave, fileTypeHint: AVFileType.wav.rawValue)

  func give(title: String, text: String, sound: Bool, vibrate: Bool, urgent: Bool) {
    if sound {
      tone?.currentTime = 0
      tone?.play()
    }
    if vibrate { AudioServicesPlaySystemSound(kSystemSoundID_Vibrate) }
    guard UIApplication.shared.applicationState != .active else { return }
    let what = UNMutableNotificationContent()
    what.title = title
    what.body = text
    what.sound = .default
    what.interruptionLevel = urgent ? .timeSensitive : .active
    UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: Self.line, content: what, trigger: nil))
  }

  /// A small sound file, in memory only.
  private static let wave: Data = {
    var points: [Int16] = []
    for (height, seconds) in notes + notes {
      let count = Int(rate * seconds)
      for at in 0..<count {
        // A sudden beginning or end would crackle.
        let edge = min(1, Double(min(at, count - at)) / (rate * 0.01))
        points.append(Int16(sin(2 * Double.pi * height * Double(at) / rate) * edge * 0.35 * Double(Int16.max)))
      }
    }
    var file = Data()
    func number<T: FixedWidthInteger>(_ value: T) {
      withUnsafeBytes(of: value.littleEndian) { file.append(contentsOf: $0) }
    }
    let size = UInt32(points.count * 2)
    file.append(contentsOf: Array("RIFF".utf8))
    number(36 + size)
    file.append(contentsOf: Array("WAVEfmt ".utf8))
    number(UInt32(16))
    number(UInt16(1))
    number(UInt16(1))
    number(UInt32(rate))
    number(UInt32(rate) * 2)
    number(UInt16(2))
    number(UInt16(16))
    file.append(contentsOf: Array("data".utf8))
    number(size)
    points.forEach { number($0) }
    return file
  }()
}
