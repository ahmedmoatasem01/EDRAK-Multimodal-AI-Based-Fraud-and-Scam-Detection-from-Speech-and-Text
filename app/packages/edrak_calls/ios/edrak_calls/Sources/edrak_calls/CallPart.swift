import AVFAudio
import CallKit
import Flutter
import PushKit
import UIKit

/// Calls on an iPhone: the push that only calls have, and Apple's own call screen. The other side is `PhoneCalls` in
/// lib/edrak_calls.dart. Everything here runs on the main thread.
///
/// Apple closes an app that gets such a push and does not show a call at once. So every push shows one, also a push
/// about nothing, which ends in the same moment.
public final class CallPart: NSObject, FlutterPlugin {
  public static let shared = CallPart()

  /// Longer than this it never rings, whatever gets lost (plan, rule R2).
  private static let ringTime: TimeInterval = 45
  private static let lookEvery: TimeInterval = 2

  private struct Call {
    let id: UUID
    let incoming: Bool
    var token: String?
    var rings: Bool
    var connected = false
    var muted = false
  }

  /// The one call of this phone.
  private var call: Call?
  /// What ended here. A push about it can still be on its way.
  private var over: [UUID] = []
  private var asks: Timer?
  private var tooLong: Timer?
  private var time = UIBackgroundTaskIdentifier.invalid
  /// Apple gives the sound to a call, and takes it back.
  private var hasSound = false
  private var address: String?

  private var channel: FlutterMethodChannel?
  private var listens = false
  /// What happened before the Dart side asked.
  private var waiting: [(String, UUID)] = []

  private let names = Names()
  private let notice = SpokenNotice()
  private let warning = WarningSound()
  private let controller = CXCallController()
  private let registry = PKPushRegistry(queue: .main)
  private let provider: CXProvider = {
    let look = CXProviderConfiguration()
    look.supportsVideo = false
    look.maximumCallGroups = 1
    look.maximumCallsPerCallGroup = 1
    look.supportedHandleTypes = [.generic]
    // The list of the Phone app goes to other devices, and what EDRAK knows stays on this one.
    look.includesCallsInRecents = false
    return CXProvider(configuration: look)
  }()

  public static func register(with registrar: FlutterPluginRegistrar) {
    shared.connect(to: registrar)
  }

  /// At every start of the app, before it is over: a push can be what started it.
  public func start() {
    provider.setDelegate(self, queue: nil)
    registry.delegate = self
    registry.desiredPushTypes = [.voIP]
    NotificationCenter.default.addObserver(
      self, selector: #selector(soundWentElsewhere), name: AVAudioSession.routeChangeNotification, object: nil)
  }

  func connect(to registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "edrak_calls/calls", binaryMessenger: registrar.messenger())
    self.channel = channel
    listens = false
    registrar.addMethodCallDelegate(self, channel: channel)
  }

  // MARK: What Dart says

  public func handle(_ method: FlutterMethodCall, result: @escaping FlutterResult) {
    let said = method.arguments as? [String: Any] ?? [:]
    let id = (said["call_id"] as? String).flatMap(UUID.init(uuidString:))
    let name = said["name"] as? String
    switch method.method {
    case "listen":
      listens = true
      result(nil)
      if let address { channel?.invokeMethod("address", arguments: address) }
      channel?.invokeMethod("sound", arguments: hasSound)
      waiting.forEach { tell($0.0, $0.1) }
      waiting = []
      return
    case "know":
      if let what = said["what"] as? [String: Any] { names.write(what) }
    case "forget":
      names.forget()
      if let call { end(call.id, .failed) }
    case "ring":
      if let id { ring(id, Names.shown(name, saved: said["saved"] as? Bool ?? true)) }
    case "talk":
      if let id { talk(id, name, connected: said["since"] is NSNumber) }
    case "mute":
      if let id, let on = said["on"] as? Bool { mute(id, on) }
    case "speak":
      speak(id, said["text"] as? String, result)
      return
    case "hush":
      notice.stop()
    case "warn":
      warning.give(
        title: said["title"] as? String ?? "", text: said["line"] as? String ?? "",
        sound: said["sound"] as? Bool ?? false, vibrate: said["vibrate"] as? Bool ?? false,
        urgent: said["fill"] as? Bool ?? false)
    case "end":
      if let id { end(id, call?.rings == true ? .unanswered : .remoteEnded) }
    case "showCall", "leaveCall", "hide":
      // Only Android shows a page of ours over the lock.
      break
    default:
      result(FlutterMethodNotImplemented)
      return
    }
    result(nil)
  }

  private func tell(_ what: String, _ id: UUID) {
    guard listens else {
      waiting.append((what, id))
      return
    }
    // The server writes ids in small letters.
    channel?.invokeMethod(what, arguments: id.uuidString.lowercased())
  }

  // MARK: The call

  private static func update(_ name: String) -> CXCallUpdate {
    let update = CXCallUpdate()
    update.remoteHandle = CXHandle(type: .generic, value: name)
    update.localizedCallerName = name
    update.hasVideo = false
    update.supportsHolding = false
    update.supportsGrouping = false
    update.supportsUngrouping = false
    update.supportsDTMF = false
    return update
  }

  /// The connection of the open app knows of the call, perhaps before the push.
  private func ring(_ id: UUID, _ name: String) {
    if over.contains(id) { return }
    if let call {
      if call.id == id, call.rings { provider.reportCall(with: id, updated: Self.update(name)) }
      return
    }
    begin(Call(id: id, incoming: true, token: nil, rings: true))
    provider.reportNewIncomingCall(with: id, update: Self.update(name)) { [weak self] error in
      if let error { self?.refused(id, error) }
    }
  }

  private func begin(_ new: Call) {
    call = new
    guard new.rings else { return }
    tooLong = Timer.scheduledTimer(withTimeInterval: Self.ringTime, repeats: false) { [weak self] _ in
      self?.stopRinging(new.id)
    }
    // Without it iOS puts the app to sleep, and it would not hear that the caller gave up.
    time = UIApplication.shared.beginBackgroundTask { [weak self] in self?.giveTimeBack() }
  }

  /// "Do not disturb", for example. Nobody hears it, and the other person hears "No answer".
  private func refused(_ id: UUID, _ error: Error) {
    let isThere = (error as? CXErrorCodeIncomingCallError)?.code == .callUUIDAlreadyExists
    if isThere || call?.id != id { return }
    forgetCall()
  }

  /// Asks the server with the token of the push, because no second push may say that the caller gave up.
  private func ask() {
    guard asks == nil, let call, call.rings, let token = call.token else { return }
    let question = ServerQuestion(server: names.server, callId: call.id, token: token)
    let look = { [weak self] in
      question.isOver { isOver in
        if isOver { self?.stopRinging(call.id) }
      }
    }
    look()
    asks = Timer.scheduledTimer(withTimeInterval: Self.lookEvery, repeats: true) { _ in look() }
  }

  /// Not when it was answered in the meantime.
  private func stopRinging(_ id: UUID) {
    guard let call, call.id == id, call.rings else { return }
    end(id, .unanswered)
  }

  private func talk(_ id: UUID, _ name: String?, connected: Bool) {
    if over.contains(id) { return }
    if call == nil {
      begin(Call(id: id, incoming: false, token: nil, rings: false))
      let shown = Names.shown(name, saved: true)
      let start = CXStartCallAction(call: id, handle: CXHandle(type: .generic, value: shown))
      controller.request(CXTransaction(action: start)) { [weak self] error in
        guard error == nil else { return }
        DispatchQueue.main.async { self?.provider.reportCall(with: id, updated: Self.update(shown)) }
      }
    }
    guard let now = call, now.id == id else { return }
    if now.rings {
      // Answered on the page of the app. Apple's screen has to know.
      controller.request(CXTransaction(action: CXAnswerCallAction(call: id))) { _ in }
    }
    if connected, !now.connected {
      call?.connected = true
      lookAtTheEar()
      if !now.incoming { provider.reportOutgoingCall(with: id, connectedAt: nil) }
    }
  }

  /// Gives back whether the person heard all of it. False at once when our own page is there to ask.
  private func speak(_ id: UUID?, _ text: String?, _ result: @escaping FlutterResult) {
    guard let text, call?.id == id, UIApplication.shared.applicationState != .active else {
      result(false)
      return
    }
    notice.say(text, hasSound: hasSound) { result($0) }
  }

  private func mute(_ id: UUID, _ on: Bool) {
    guard let call, call.id == id, call.muted != on else { return }
    controller.request(CXTransaction(action: CXSetMutedCallAction(call: id, muted: on))) { _ in }
  }

  private func end(_ id: UUID, _ why: CXCallEndedReason) {
    remember(id)
    guard call?.id == id else { return }
    forgetCall()
    provider.reportCall(with: id, endedAt: nil, reason: why)
  }

  private func remember(_ id: UUID) {
    if over.contains(id) { return }
    over.append(id)
    if over.count > 20 { over.removeFirst() }
  }

  /// The screen goes dark at the ear, so that no cheek hangs up, but only while the sound comes out there.
  private func lookAtTheEar() {
    let outputs = AVAudioSession.sharedInstance().currentRoute.outputs
    UIDevice.current.isProximityMonitoringEnabled =
      call?.connected == true && outputs.contains { $0.portType == .builtInReceiver }
  }

  @objc private func soundWentElsewhere() {
    DispatchQueue.main.async { self.lookAtTheEar() }
  }

  private func forgetCall() {
    call = nil
    lookAtTheEar()
    notice.stop()
    quiet()
  }

  private func quiet() {
    asks?.invalidate()
    asks = nil
    tooLong?.invalidate()
    tooLong = nil
    giveTimeBack()
  }

  private func giveTimeBack() {
    guard time != .invalid else { return }
    UIApplication.shared.endBackgroundTask(time)
    time = .invalid
  }
}

// MARK: The push

extension CallPart: PKPushRegistryDelegate {
  public func pushRegistry(
    _ registry: PKPushRegistry, didUpdate pushCredentials: PKPushCredentials, for type: PKPushType
  ) {
    let new = pushCredentials.token.map { String(format: "%02x", $0) }.joined()
    address = new
    if listens { channel?.invokeMethod("address", arguments: new) }
  }

  public func pushRegistry(
    _ registry: PKPushRegistry,
    didReceiveIncomingPushWith payload: PKPushPayload,
    for type: PKPushType,
    completion: @escaping () -> Void
  ) {
    let ids = payload.dictionaryPayload
    let known = (ids["call_id"] as? String).flatMap(UUID.init(uuidString:))
    let id = known ?? UUID()
    let isNew = call == nil && known != nil && !over.contains(id)
    if isNew { begin(Call(id: id, incoming: true, token: nil, rings: true)) }
    provider.reportNewIncomingCall(with: id, update: Self.update(Names.nobody)) { [weak self] error in
      completion()
      if let error { self?.refused(id, error) }
    }
    guard call?.id == id, names.server != nil else {
      // Over already, another call is there, or nobody is signed in on this phone.
      end(id, .failed)
      provider.reportCall(with: id, endedAt: nil, reason: .failed)
      return
    }
    call?.token = ids["ring_token"] as? String
    if let chat = ids["conversation_id"] as? String, let name = names.of(chat) {
      provider.reportCall(with: id, updated: Self.update(name))
    }
    if call?.rings == true { tell("rings", id) }
    ask()
  }
}

// MARK: What the person does on Apple's screen

extension CallPart: CXProviderDelegate {
  public func providerDidReset(_ provider: CXProvider) {
    guard let call else { return }
    remember(call.id)
    forgetCall()
    tell("hungUp", call.id)
  }

  public func provider(_ provider: CXProvider, perform action: CXStartCallAction) {
    prepareSound()
    provider.reportOutgoingCall(with: action.callUUID, startedConnectingAt: nil)
    action.fulfill()
  }

  public func provider(_ provider: CXProvider, perform action: CXAnswerCallAction) {
    guard let now = call, now.id == action.callUUID else {
      action.fail()
      return
    }
    prepareSound()
    call?.rings = false
    quiet()
    tell("answered", now.id)
    action.fulfill()
  }

  public func provider(_ provider: CXProvider, perform action: CXEndCallAction) {
    let id = action.callUUID
    if let now = call, now.id == id {
      // The app may know nothing of this call yet. The server hears of it either way, and twice is once.
      if now.rings, let token = now.token {
        ServerQuestion(server: names.server, callId: id, token: token).decline()
      }
      tell(now.rings ? "declined" : "hungUp", id)
      forgetCall()
    }
    remember(id)
    action.fulfill()
  }

  public func provider(_ provider: CXProvider, perform action: CXSetMutedCallAction) {
    if call?.id == action.callUUID {
      call?.muted = action.isMuted
      tell(action.isMuted ? "muted" : "unmuted", action.callUUID)
    }
    action.fulfill()
  }

  public func provider(_ provider: CXProvider, didActivate audioSession: AVAudioSession) {
    soundIs(true)
  }

  public func provider(_ provider: CXProvider, didDeactivate audioSession: AVAudioSession) {
    soundIs(false)
  }

  private func soundIs(_ on: Bool) {
    hasSound = on
    if on { notice.soundIsThere() }
    if listens { channel?.invokeMethod("sound", arguments: on) }
  }

  /// Apple switches the sound on itself, a moment later. It only has to know which kind.
  private func prepareSound() {
    let session = AVAudioSession.sharedInstance()
    try? session.setCategory(.playAndRecord, mode: .voiceChat, options: [.allowBluetoothHFP])
    // Without it an iPhone does not vibrate while its microphone is on, and a warning must be felt (plan, rule R4).
    try? session.setAllowHapticsAndSystemSoundsDuringRecording(true)
  }
}
