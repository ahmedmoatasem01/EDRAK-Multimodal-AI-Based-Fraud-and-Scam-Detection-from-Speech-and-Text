import 'dart:async';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// The lines that the app itself puts on the screen of the phone. The package has one place for the whole app that hears
/// of a tap, so it is opened only here.
abstract final class PhoneLines {
  static final package = FlutterLocalNotificationsPlugin();

  static final _taps = StreamController<String>.broadcast();
  static Future<void>? _opened;

  /// What a tapped line carried. The test ring carries nothing.
  static Stream<String> get taps => _taps.stream;

  static Future<void> open() => _opened ??= package.initialize(
    settings: const InitializationSettings(
      android: AndroidInitializationSettings('ic_notification'),
      // The page asks for the permission, not the start of this part.
      iOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      ),
    ),
    onDidReceiveNotificationResponse: (tap) {
      if (tap.payload case final payload?) _taps.add(payload);
    },
  );
}
