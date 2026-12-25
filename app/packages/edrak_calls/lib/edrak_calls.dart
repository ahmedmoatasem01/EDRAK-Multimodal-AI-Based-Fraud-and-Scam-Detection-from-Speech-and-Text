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
}

/// The sound and the vibration of a warning on an iPhone. The other side is `WarningPart.swift`.
abstract final class AppleWarning {
  static const _channel = MethodChannel('edrak_calls/warning');

  static Future<void> give({required bool sound, required bool vibrate}) =>
      _channel.invokeMethod<void>('give', {'sound': sound, 'vibrate': vibrate});
}

/// A call on an Android phone. The other side is `EdrakCallsPlugin.kt`.
abstract final class AndroidCalls {
  static const _channel = MethodChannel('edrak_calls/calls');

  /// [onWish] gets `answered`, `declined` or `hungUp`, and the id of the call. Gives back the call that was answered
  /// before the app was there.
  static Future<String?> listen(
    void Function(String what, String callId) onWish,
  ) {
    _channel.setMethodCallHandler(
      (call) async => onWish(call.method, call.arguments as String),
    );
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

  static Future<void> end(String callId) =>
      _channel.invokeMethod<void>('end', {'call_id': callId});

  static Future<void> showCall() => _channel.invokeMethod<void>('showCall');

  static Future<void> leaveCall({required bool ask}) =>
      _channel.invokeMethod<void>('leaveCall', {'ask': ask});

  static Future<void> hide() => _channel.invokeMethod<void>('hide');
}
