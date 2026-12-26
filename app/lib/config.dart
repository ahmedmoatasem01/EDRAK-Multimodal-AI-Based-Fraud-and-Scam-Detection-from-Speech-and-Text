import 'package:flutter/foundation.dart';

/// Settings of a build. They come from `config/dev.json` or `config/pilot.json`
/// through `--dart-define-from-file`. No secret belongs in these files.
abstract final class Config {
  static const flavour = String.fromEnvironment(
    'EDRAK_FLAVOUR',
    defaultValue: 'dev',
  );

  /// The app talks to the fake back end instead of a server (task 1.8).
  static const fakeBackend = bool.fromEnvironment(
    'EDRAK_FAKE_BACKEND',
    defaultValue: true,
  );

  /// Empty in the pilot settings until the public server exists (task 5.8). Then the app says "No connection", and it
  /// does the same with an address without TLS, unless a developer tries it out with a laptop.
  static final serverUrl = needsTls && !hasTls(_serverUrl) ? '' : _serverUrl;
  static const _serverUrl = String.fromEnvironment('EDRAK_SERVER_URL');

  /// What the testers get never speaks without TLS. Android's own rule against it does not count for Dart.
  /// A profile build of the team may, because an iPhone opens a debug build only on the cable.
  static const needsTls = kReleaseMode || flavour != 'dev';

  /// Whether nobody on the way can read what goes to this address.
  static bool hasTls(String address) =>
      const {'https', 'wss'}.contains(Uri.tryParse(address)?.scheme);

  /// The id of the web client in the team's Google project. It is no secret. Empty: no sign-in with Google.
  static const googleClientId = String.fromEnvironment(
    'EDRAK_GOOGLE_CLIENT_ID',
  );
}
