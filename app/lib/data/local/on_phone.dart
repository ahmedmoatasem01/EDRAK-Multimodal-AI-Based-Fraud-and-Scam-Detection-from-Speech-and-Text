import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Small things of this phone: the sign-in, the ticks of Help now and the number of my bank. The last two never go to
/// the server.
abstract interface class OnPhone {
  /// Null also when it cannot be read.
  Future<String?> read(String key);

  /// Throws a [PlatformException] when it cannot be read now. For what must not be taken for missing.
  Future<String?> need(String key);

  /// Null takes it away.
  Future<void> write(String key, String? value);

  /// Like [write], but throws when it was not kept.
  Future<void> keep(String key, String value);

  /// Takes everything away.
  Future<void> clear();
}

final onPhoneProvider = Provider<OnPhone>((_) => const _Encrypted());

/// Encrypted with a key that does not leave the phone, so a copy of the phone's data cannot be read.
class _Encrypted implements OnPhone {
  const _Encrypted();

  static const _storage = FlutterSecureStorage(
    // On an error the package would take everything away without a word, also the key of the chats.
    aOptions: AndroidOptions(resetOnError: false),
    // The same for the tokens and the key of the chats: a call can come in while the phone is still locked.
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
  );

  @override
  Future<String?> need(String key) => _storage.read(key: key);

  @override
  Future<void> keep(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> clear() => _storage.deleteAll();

  @override
  Future<String?> read(String key) async {
    try {
      return await need(key);
    } on PlatformException {
      // Unreadable, for example after the data came from another phone. The app goes on without it.
      return null;
    }
  }

  @override
  Future<void> write(String key, String? value) async {
    try {
      await _storage.write(key: key, value: value);
    } on PlatformException {
      // It holds until the app closes.
    }
  }
}
