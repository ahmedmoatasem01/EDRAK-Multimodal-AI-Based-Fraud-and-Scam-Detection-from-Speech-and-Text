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

  /// Empty in the pilot settings until the public server exists (task 5.8).
  static const serverUrl = String.fromEnvironment('EDRAK_SERVER_URL');

  /// The id of the web client in the team's Google project. It is no secret. Empty: no sign-in with Google.
  static const googleClientId = String.fromEnvironment(
    'EDRAK_GOOGLE_CLIENT_ID',
  );
}
