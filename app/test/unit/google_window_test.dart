import 'package:edrak/data/repositories/backend.dart';
import 'package:edrak/features/join/google_window.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in_platform_interface/google_sign_in_platform_interface.dart';

/// Google's side of the phone, without Google.
class _Phone extends GoogleSignInPlatform {
  final clientIds = <String?>[];
  String? token = 'the-proof';
  GoogleSignInExceptionCode? problem;

  @override
  Future<void> init(InitParameters params) async =>
      clientIds.add(params.serverClientId);

  @override
  bool supportsAuthenticate() => true;

  @override
  Future<AuthenticationResults> authenticate(AuthenticateParameters _) async {
    if (problem case final code?) throw GoogleSignInException(code: code);
    return AuthenticationResults(
      user: const GoogleSignInUserData(email: 'nour@mail.example', id: '1001'),
      authenticationTokens: AuthenticationTokenData(idToken: token),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('EDRAK asked Google for ${invocation.memberName}');
}

void main() {
  late _Phone phone;
  setUp(() => GoogleSignInPlatform.instance = phone = _Phone());

  final failed = throwsA(
    isA<BackendException>().having((one) => one.code, 'code', 'google_failed'),
  );

  test('gives the proof that Google made for the server', () async {
    final window = googleWindow('web-id')!;
    expect(await window(), 'the-proof');
    expect(await window(), 'the-proof');
    expect(phone.clientIds, ['web-id']);
  });

  test('closing the window is no problem', () async {
    phone.problem = GoogleSignInExceptionCode.canceled;
    expect(await googleWindow('web-id')!(), isNull);
  });

  test('anything else is a problem, and trying again works', () async {
    final window = googleWindow('web-id')!;
    phone.problem = GoogleSignInExceptionCode.unknownError;
    await expectLater(window(), failed);
    phone.problem = null;
    phone.token = null;
    await expectLater(window(), failed);
    phone.token = 'the-proof';
    expect(await window(), 'the-proof');
  });

  test('without the id of the team there is no window', () {
    expect(googleWindow(''), isNull);
  });
}
