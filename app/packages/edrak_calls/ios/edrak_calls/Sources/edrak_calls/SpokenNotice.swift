import AVFAudio

/// The notice of a call for somebody who answered on Apple's page, where ours cannot show (plan, rule R3). A voice of the
/// phone reads the text of docs/COPY.md, until the team has recorded it. It needs no network.
final class SpokenNotice: NSObject, AVSpeechSynthesizerDelegate {
  private let voice = AVSpeechSynthesizer()
  private var answer: ((Bool) -> Void)?
  private var text: String?

  override init() {
    super.init()
    voice.delegate = self
    // The sound that Apple gave to the call.
    voice.usesApplicationAudioSession = true
  }

  /// [answer] gets true when the person heard all of it. It waits until the call has its sound.
  func say(_ text: String, hasSound: Bool, _ answer: @escaping (Bool) -> Void) {
    stop()
    self.answer = answer
    self.text = text
    if hasSound { soundIsThere() }
  }

  func soundIsThere() {
    guard let text else { return }
    self.text = nil
    let line = AVSpeechUtterance(string: text)
    line.voice = AVSpeechSynthesisVoice(language: "en-US")
    // Nobody misses the first word while the phone still goes to the ear.
    line.preUtteranceDelay = 0.6
    voice.speak(line)
  }

  func stop() {
    text = nil
    finish(false)
    voice.stopSpeaking(at: .immediate)
  }

  private func finish(_ heard: Bool) {
    let answer = self.answer
    self.answer = nil
    answer?(heard)
  }

  func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
    DispatchQueue.main.async { self.finish(true) }
  }
}
