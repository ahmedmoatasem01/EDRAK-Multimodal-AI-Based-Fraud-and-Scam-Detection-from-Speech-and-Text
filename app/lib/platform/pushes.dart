import 'dart:async';

import 'package:edrak_calls/edrak_calls.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:edrak/config.dart';
import 'package:edrak/platform/phone_lines.dart';
import 'package:edrak/texts.dart';

/// The pushes of this phone. A push holds one fixed line and ids (rule R5), so all that comes from here is the id of a
/// chat.
abstract interface class Pushes {
  /// The chat of the push that started the app. Null when the app was opened in another way.
  Future<String?> first();

  /// The chats of the pushes tapped while the app runs.
  Stream<String> get later;

  /// The address of this phone, after [start] and whenever it changes.
  Stream<String> get addresses;

  /// Only for somebody who signed in: Google or Apple hears of this phone. False when it does not work now.
  Future<bool> start();

  /// This phone gets no more pushes. False when it does not work now.
  Future<bool> stop();

  /// The person looks at the app, so its lines leave the screen of the phone.
  Future<void> clear();

  /// A message came to the app itself while nobody looks at it, as during a call. The server sends no push then, so the
  /// app shows the same line. [warned]: the chat has a warning that nobody saw yet, and its line must stay.
  Future<void> show(String conversationId, {required bool warned});
}

/// Many messages of one chat are one sound, as with the pushes of the server (`push.py`).
class OneSound {
  static const quiet = Duration(seconds: 10);

  final _last = <String, DateTime>{};

  bool mayShow(String conversationId, DateTime now) {
    _last.removeWhere((_, at) => now.difference(at) >= quiet);
    if (_last.containsKey(conversationId)) return false;
    _last[conversationId] = now;
    return true;
  }

  /// The person looked at the app.
  void clear() => _last.clear();
}

String _lineOf({required bool warned}) =>
    warned ? Texts.warningElsewhere : Texts.pushMessage;

final pushesProvider = Provider<Pushes>(
  (_) => Config.fakeBackend
      ? const NoPushes()
      : defaultTargetPlatform == TargetPlatform.iOS
      ? _ApplePushes()
      : _GooglePushes(),
);

/// With the fake back end nobody sends one.
class NoPushes implements Pushes {
  const NoPushes();

  @override
  Future<String?> first() async => null;

  @override
  Stream<String> get later => const Stream.empty();

  @override
  Stream<String> get addresses => const Stream.empty();

  @override
  Future<bool> start() async => true;

  @override
  Future<bool> stop() async => true;

  @override
  Future<void> clear() async {}

  @override
  Future<void> show(String conversationId, {required bool warned}) async {}
}

class _GooglePushes implements Pushes {
  _GooglePushes() {
    FirebaseMessaging.onMessageOpenedApp.map(_chat).listen((id) {
      if (id != null) _taps.add(id);
    });
    PhoneLines.taps.listen(_taps.add);
  }

  /// The server names it in every push (`push_fcm.py`).
  static const _channel = AndroidNotificationChannel(
    'messages',
    Texts.pushChannel,
    importance: Importance.high,
  );

  static final _notifications = PhoneLines.package;

  // It lives as long as the app.
  final _taps = StreamController<String>.broadcast();
  final _oneSound = OneSound();

  /// Null in a build without the file of the team's Firebase project. Then there are no pushes.
  late final Future<FirebaseMessaging?> _firebase = _open();

  static Future<FirebaseMessaging?> _open() async {
    try {
      await Firebase.initializeApp();
      return FirebaseMessaging.instance;
    } on Object {
      return null;
    }
  }

  static String? _chat(RemoteMessage? message) =>
      switch (message?.data['conversation_id']) {
        final String id => id,
        _ => null,
      };

  @override
  Future<String?> first() async {
    final firebase = await _firebase;
    final chat = _chat(await firebase?.getInitialMessage());
    if (chat != null) return chat;
    // A line of the app itself can stay longer than the app.
    try {
      final start = await _notifications.getNotificationAppLaunchDetails();
      return start?.didNotificationLaunchApp ?? false
          ? start?.notificationResponse?.payload
          : null;
    } on Exception {
      return null;
    }
  }

  @override
  Stream<String> get later => _taps.stream;

  @override
  Stream<String> get addresses async* {
    if (await _firebase case final firebase?) yield* firebase.onRegistered;
  }

  @override
  Future<bool> start() async {
    final firebase = await _firebase;
    if (firebase == null) return false;
    await _notifications
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.createNotificationChannel(_channel);
    try {
      await firebase.register();
      return true;
    } on Exception {
      return false;
    }
  }

  @override
  Future<bool> stop() async {
    try {
      await (await _firebase)?.unregister();
      return true;
    } on Exception {
      return false;
    }
  }

  @override
  Future<void> clear() async {
    _oneSound.clear();
    // Only the messages. A call can ring on a line of its own while the app opens.
    for (final line in await _notifications.getActiveNotifications()) {
      if (line
          case ActiveNotification(
            :final id?,
            :final tag,
            channelId: final channel?,
          )
          when channel == _channel.id) {
        await _notifications.cancel(id: id, tag: tag);
      }
    }
  }

  @override
  Future<void> show(String conversationId, {required bool warned}) async {
    if (!_oneSound.mayShow(conversationId, DateTime.now())) return;
    try {
      await PhoneLines.open();
      await _notifications.show(
        // The number and the tag that Firebase gives the push about this chat, so there is one line for each chat.
        id: 0,
        title: _lineOf(warned: warned),
        payload: conversationId,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            _channel.id,
            _channel.name,
            importance: _channel.importance,
            priority: Priority.high,
            category: AndroidNotificationCategory.message,
            tag: conversationId,
          ),
        ),
      );
    } on Exception {
      // The message waits in its chat.
    }
  }
}

class _ApplePushes implements Pushes {
  _ApplePushes() {
    ApplePush.listen(onAddress: _addresses.add, onTap: _taps.add);
  }

  // They live as long as the app.
  final _addresses = StreamController<String>.broadcast();
  final _taps = StreamController<String>.broadcast();
  final _oneSound = OneSound();

  @override
  Future<String?> first() => ApplePush.first();

  @override
  Stream<String> get later => _taps.stream;

  @override
  Stream<String> get addresses => _addresses.stream;

  @override
  Future<bool> start() async {
    await ApplePush.start();
    return true;
  }

  @override
  Future<bool> stop() async {
    await ApplePush.stop();
    return true;
  }

  @override
  Future<void> clear() {
    _oneSound.clear();
    return ApplePush.clear();
  }

  @override
  Future<void> show(String conversationId, {required bool warned}) async {
    if (!_oneSound.mayShow(conversationId, DateTime.now())) return;
    try {
      await ApplePush.show(conversationId, _lineOf(warned: warned));
    } on Exception {
      // The message waits in its chat.
    }
  }
}
