import 'package:flutter/services.dart';

/// The pushes of an iPhone, straight from Apple. The other side is `PushPart.swift`.
abstract final class ApplePush {
  static const _channel = MethodChannel('edrak_calls/push');

  /// [onAddress] gets the address of this phone after [start]. [onTap] gets the chat of a push that was tapped.
  static void listen({
    required void Function(String address) onAddress,
    required void Function(String conversationId) onTap,
  }) => _channel.setMethodCallHandler((call) async {
    switch ((call.method, call.arguments)) {
      case ('address', final String address):
        onAddress(address);
      case ('tapped', final String conversationId):
        onTap(conversationId);
    }
  });

  /// The chat of the push that started the app. After this question later taps go to [listen].
  static Future<String?> first() => _channel.invokeMethod<String>('first');

  static Future<void> start() => _channel.invokeMethod<void>('start');

  static Future<void> stop() => _channel.invokeMethod<void>('stop');

  /// Takes the lines of EDRAK off the screen.
  static Future<void> clear() => _channel.invokeMethod<void>('clear');

  /// The app itself shows a line, in the place of a push about this chat. A tap on it goes the same way.
  static Future<void> show(String conversationId, String line) =>
      _channel.invokeMethod<void>('show', {
        'conversation_id': conversationId,
        'line': line,
      });
}

/// The sound and the vibration of a warning on an iPhone. The other side is `WarningPart.swift`.
abstract final class AppleWarning {
  static const _channel = MethodChannel('edrak_calls/warning');

  static Future<void> give({required bool sound, required bool vibrate}) =>
      _channel.invokeMethod<void>('give', {'sound': sound, 'vibrate': vibrate});
}

/// A call, as the phone itself sees it. The other side is `EdrakCallsPlugin.kt` or `CallPart.swift`.
abstract final class PhoneCalls {
  static const _channel = MethodChannel('edrak_calls/calls');

  /// [onWish] gets `answered`, `declined` or `hungUp`, on an iPhone also `rings`, `muted` or `unmuted`, and the id of
  /// the call. Only an iPhone has the other two: whether a call may use the sound now, and the address of this phone
  /// for the pushes of calls. Gives back the call that was answered before the app was there.
  static Future<String?> listen(
    void Function(String what, String callId) onWish, {
    required void Function({required bool on}) onSound,
    required void Function(String address) onAddress,
  }) {
    _channel.setMethodCallHandler((call) async {
      switch ((call.method, call.arguments)) {
        case ('sound', final bool on):
          onSound(on: on);
        case ('address', final String address):
          onAddress(address);
        case (final what, final String callId):
          onWish(what, callId);
      }
    });
    return _channel.invokeMethod<String>('listen');
  }

  static Future<void> know(Map<String, Object> what) =>
      _channel.invokeMethod<void>('know', {'what': what});

  static Future<void> forget() => _channel.invokeMethod<void>('forget');

  static Future<void> ring(
    String callId, {
    required String? name,
    required bool saved,
  }) => _channel.invokeMethod<void>('ring', {
    'call_id': callId,
    'name': name,
    'saved': saved,
  });

  static Future<void> talk(
    String callId, {
    required String? name,
    required DateTime? since,
  }) => _channel.invokeMethod<void>('talk', {
    'call_id': callId,
    'name': name,
    'since': since?.millisecondsSinceEpoch,
  });

  /// Only on an iPhone: Apple's own page of the call has the same button.
  static Future<void> mute(String callId, {required bool on}) =>
      _channel.invokeMethod<void>('mute', {'call_id': callId, 'on': on});

  static Future<void> end(String callId) =>
      _channel.invokeMethod<void>('end', {'call_id': callId});

  /// A warning while they talk (rule R4): a tone that is part of the sound of the call, a vibration, and a line on the
  /// phone when the app is not on the screen. [fill]: Android may open the page of the call over the lock.
  static Future<void> warn(
    String callId, {
    required String title,
    required String line,
    required bool sound,
    required bool vibrate,
    required bool fill,
  }) => _channel.invokeMethod<void>('warn', {
    'call_id': callId,
    'title': title,
    'line': line,
    'sound': sound,
    'vibrate': vibrate,
    'fill': fill,
  });

  /// Only on an iPhone, where Apple's page hides ours: reads the notice to the person who answered. False when they did
  /// not hear all of it, or when our page is there to ask.
  static Future<bool> speak(String callId, String text) async =>
      await _channel.invokeMethod<bool>('speak', {
        'call_id': callId,
        'text': text,
      }) ??
      false;

  static Future<void> hush() => _channel.invokeMethod<void>('hush');

  static Future<void> showCall() => _channel.invokeMethod<void>('showCall');

  static Future<void> leaveCall({required bool ask}) =>
      _channel.invokeMethod<void>('leaveCall', {'ask': ask});

  static Future<void> hide() => _channel.invokeMethod<void>('hide');
}
