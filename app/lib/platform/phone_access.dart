import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart' as handler;

import 'package:edrak/texts.dart';

/// What EDRAK needs from the phone.
enum Access { notifications, microphone, fullScreen }

/// [ask]: the phone can still show its question. [refused]: only its settings can change it.
enum AccessState { on, ask, refused }

/// The permissions of the phone, and a ring to try them.
abstract interface class PhoneAccess {
  /// Null: this phone does not have it, so there is nothing to show.
  Future<AccessState?> state(Access access);

  /// Shows the phone's question, or the settings when there is no question.
  Future<AccessState?> ask(Access access);
  Future<void> openSettings([Access? access]);

  /// Who built the phone, for example "samsung". Empty when it does not matter.
  Future<String> maker();

  /// False when the phone does not let it ring.
  Future<bool> ring(Duration time);
  Future<void> stopRing();
}

final phoneAccessProvider = Provider<PhoneAccess>((_) => _ThisPhone());

class _ThisPhone implements PhoneAccess {
  static const _channel = MethodChannel('edrak/phone');
  static const _ringId = 1;
  static final _notifications = FlutterLocalNotificationsPlugin();
  static bool _ready = false;

  bool get _android => defaultTargetPlatform == TargetPlatform.android;

  handler.Permission _of(Access access) => access == Access.microphone
      ? handler.Permission.microphone
      : handler.Permission.notification;

  @override
  Future<AccessState?> state(Access access) async {
    if (access == Access.fullScreen) {
      if (!_android) return null;
      return await _channel.invokeMethod<bool>('fullScreenAllowed') ?? false
          ? AccessState.on
          : AccessState.ask;
    }
    return switch (await _of(access).status) {
      handler.PermissionStatus.granted ||
      handler.PermissionStatus.limited ||
      handler.PermissionStatus.provisional => AccessState.on,
      handler.PermissionStatus.denied => AccessState.ask,
      _ => AccessState.refused,
    };
  }

  @override
  Future<AccessState?> ask(Access access) async {
    if (access == Access.fullScreen) {
      await openSettings(access);
      return state(access);
    }
    return await _of(access).request().isGranted
        ? AccessState.on
        : AccessState.refused;
  }

  @override
  Future<void> openSettings([Access? access]) async {
    if (access == Access.fullScreen &&
        _android &&
        (await _channel.invokeMethod<bool>('openFullScreenSettings') ??
            false)) {
      return;
    }
    await handler.openAppSettings();
  }

  @override
  Future<String> maker() async =>
      _android ? await _channel.invokeMethod<String>('maker') ?? '' : '';

  /// The phone's own ringtone. The real ringing of task 7.4 gets its own channel, because a channel can never change
  /// its sound.
  @override
  Future<bool> ring(Duration time) async {
    if (await state(Access.notifications) != AccessState.on) return false;
    try {
      if (!_ready) {
        await _notifications.initialize(
          settings: const InitializationSettings(
            android: AndroidInitializationSettings('ic_notification'),
            // The page asks for the permission, not the start of this part.
            iOS: DarwinInitializationSettings(
              requestAlertPermission: false,
              requestBadgePermission: false,
              requestSoundPermission: false,
            ),
          ),
        );
        _ready = true;
      }
      await _notifications.show(
        id: _ringId,
        title: Texts.pushCall,
        body: Texts.testRing,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            'test_ring',
            Texts.testRing,
            importance: Importance.max,
            priority: Priority.max,
            category: AndroidNotificationCategory.call,
            sound: const UriAndroidNotificationSound(
              'content://settings/system/ringtone',
            ),
            audioAttributesUsage: AudioAttributesUsage.notificationRingtone,
            // Android's FLAG_INSISTENT: the sound goes on until the notification is gone.
            additionalFlags: Int32List.fromList([4]),
            timeoutAfter: time.inMilliseconds,
          ),
          iOS: const DarwinNotificationDetails(),
        ),
      );
      return true;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<void> stopRing() async {
    if (_ready) await _notifications.cancel(id: _ringId);
  }
}
