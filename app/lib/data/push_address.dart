import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:edrak/config.dart';
import 'package:edrak/data/backend_provider.dart';
import 'package:edrak/data/local/on_phone.dart';
import 'package:edrak/data/models/rest.dart';
import 'package:edrak/data/repositories/backend.dart';
import 'package:edrak/data/repositories/server_backend.dart';
import 'package:edrak/platform/call_phone.dart';
import 'package:edrak/platform/phone_access.dart';
import 'package:edrak/platform/pushes.dart';

/// Tells the server where pushes reach this phone. The app keeps it alive.
final pushAddressProvider = Provider<void>((ref) {
  if (Config.fakeBackend) return;
  final keeper = PushAddressKeeper(
    backend: ref.watch(backendProvider),
    pushes: ref.watch(pushesProvider),
    phone: ref.watch(onPhoneProvider),
    access: ref.watch(phoneAccessProvider),
    calls: ref.watch(callPhoneProvider).address,
  );
  final life = AppLifecycleListener(onResume: keeper.resumed);
  ref
    ..onDispose(life.dispose)
    ..onDispose(keeper.close);
  unawaited(keeper.begin());
});

class PushAddressKeeper {
  PushAddressKeeper({
    required this._backend,
    required this._pushes,
    required this._phone,
    required this._access,
    required this._calls,
  });

  static const _key = 'push_address';

  final Backend _backend;
  final Pushes _pushes;
  final OnPhone _phone;
  final PhoneAccess _access;
  final ValueListenable<String?> _calls;

  StreamSubscription<String>? _addresses;
  bool _started = false;
  bool _closed = false;
  bool _looking = false;
  bool _again = false;

  /// What the server knows from this start of the app.
  (String, String?, bool)? _told;

  Future<void> begin() async {
    _backend.online.addListener(_look);
    _calls.addListener(_look);
    _addresses = _pushes.addresses.listen((address) async {
      await _phone.write(_key, address);
      _look();
    });
    unawaited(_pushes.clear());
    // Somebody signed out without a connection.
    if (!await ServerBackend.signedIn(_phone)) await forget(_pushes, _phone);
    _look();
  }

  void resumed() {
    unawaited(_pushes.clear());
    _look();
  }

  void close() {
    _closed = true;
    _backend.online.removeListener(_look);
    _calls.removeListener(_look);
    unawaited(_addresses?.cancel());
  }

  /// This phone gets no more pushes. Without a connection the next start of the app tries it again.
  static Future<void> forget(Pushes pushes, OnPhone phone) async {
    if (await phone.read(_key) == null) return;
    if (await pushes.stop()) await phone.write(_key, null);
  }

  void _look() {
    if (_looking) {
      _again = true;
      return;
    }
    _looking = true;
    unawaited(
      _tell().whenComplete(() {
        _looking = false;
        if (!_again) return;
        _again = false;
        _look();
      }),
    );
  }

  Future<void> _tell() async {
    // Connected means signed in.
    if (_closed || !_backend.online.value) return;
    if (!_started) _started = await _pushes.start();
    final address = await _phone.read(_key);
    if (address == null) return;
    final fullScreen = await _access.state(Access.fullScreen) == AccessState.on;
    final calls = _calls.value;
    final now = (address, calls, fullScreen);
    if (_closed || _told == now) return;
    try {
      await _backend.savePushAddress(
        PushAddress(
          pushToken: address,
          voipToken: calls,
          fullScreenOk: fullScreen,
        ),
      );
      _told = now;
    } on OfflineException {
      // The next connection tries it again.
    } on BackendException {
      // The same.
    }
  }
}
