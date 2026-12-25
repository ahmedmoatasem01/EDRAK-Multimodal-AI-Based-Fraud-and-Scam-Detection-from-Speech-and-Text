import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Small things of this phone: the sign-in, the ticks of Help now and the number of my bank. The last two never go to
/// the server.
abstract interface class OnPhone {
  Future<String?> read(String key);

  /// Null takes it away.
  Future<void> write(String key, String? value);
}

final onPhoneProvider = Provider<OnPhone>((_) => const _Encrypted());

/// Encrypted with a key that does not leave the phone, so a copy of the phone's data cannot be read.
class _Encrypted implements OnPhone {
  const _Encrypted();

  static const _storage = FlutterSecureStorage(
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
  );

  @override
  Future<String?> read(String key) async {
    try {
      return await _storage.read(key: key);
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
