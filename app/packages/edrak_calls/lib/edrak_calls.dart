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
