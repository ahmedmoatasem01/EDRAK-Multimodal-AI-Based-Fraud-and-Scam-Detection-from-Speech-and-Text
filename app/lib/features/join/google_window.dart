import 'package:edrak/config.dart';
import 'package:edrak/data/repositories/backend.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';

/// Gives the proof of Google that this person signs in, or null when they closed the window. The server checks it.
typedef GoogleWindow = Future<String?> Function();

/// Null when this build cannot sign in with Google. Then the welcome page does not offer it.
final googleTokenProvider = Provider<GoogleWindow?>((_) {
  // The fake back end takes anything.
  if (Config.fakeBackend) return () async => '';
  return googleWindow(Config.googleClientId);
});

/// Google's own window. [clientId] is the id of the web client: the proof is made for the server.
GoogleWindow? googleWindow(String clientId) {
  if (clientId.isEmpty) return null;
  var ready = false;
  return () async {
    try {
      if (!ready) {
        await GoogleSignIn.instance.initialize(serverClientId: clientId);
        ready = true;
      }
      final account = await GoogleSignIn.instance.authenticate();
      // Only the proof. The name and the picture of the account stay with Google.
      return account.authentication.idToken ??
          (throw const BackendException('google_failed'));
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.canceled) return null;
      throw const BackendException('google_failed');
    }
  };
}
