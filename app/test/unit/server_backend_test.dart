import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:edrak/data/models/server_message.dart';
import 'package:edrak/data/models/values.dart';
import 'package:edrak/data/repositories/backend.dart';
import 'package:edrak/data/repositories/server_backend.dart';
import 'package:edrak/features/join/signed_in.dart';
import 'package:edrak/router.dart';
import 'package:flutter_test/flutter_test.dart';

import '../still_store.dart';

typedef _Request = ({String method, String path, Object? body, String? token});

/// A server in memory. It knows which tokens are good now.
class _Server implements HttpClientAdapter {
  final requests = <_Request>[];
  String access = 'access-1';
  String refresh = 'refresh-1';
  int number = 1;

  /// Why every refresh token is refused.
  String? closed;
  bool gone = false;

  /// The next answers for a path, before the usual one.
  final special = <String, (int, String)>{};

  /// Paths that answer only when the test says so.
  final waits = <String, Completer<void>>{};

  List<String> get paths => [for (final one in requests) one.path];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? stream,
    Future<void>? cancelled,
  ) async {
    final token = options.headers['Authorization'] as String?;
    final request = (
      method: options.method,
      path: options.uri.path,
      body: options.data == null ? null : jsonDecode(options.data as String),
      token: token?.replaceFirst('Bearer ', ''),
    );
    requests.add(request);
    await waits[request.path]?.future;
    if (gone) throw const SocketException('no route');
    final (status, text) = special.remove(request.path) ?? _answer(request);
    return ResponseBody.fromString(text, status);
  }

  static (int, String) _error(int status, String code, [int wait = 0]) => (
    status,
    jsonEncode({
      'error': {'code': code, 'retry_after_s': wait},
    }),
  );

  (int, String) _answer(_Request request) {
    switch (request.path) {
      case '/v1/auth/email/start' || '/v1/auth/logout':
        return (204, '');
      case '/v1/auth/email/verify':
        return (
          200,
          jsonEncode({
            'access': access,
            'refresh': refresh,
            'account_id': 'c9dd6507-6b53-5ae5-ac19-c20d66804e6a',
            'is_new': true,
          }),
        );
      case '/v1/auth/refresh':
        if (closed case final why?) return _error(401, why);
        if ((request.body! as Map)['refresh'] != refresh) {
          return _error(401, 'expired');
        }
        number++;
        access = 'access-$number';
        refresh = 'refresh-$number';
        return (200, jsonEncode({'access': access, 'refresh': refresh}));
    }
    if (request.token != access || closed != null) {
      return _error(401, closed ?? 'signed_out');
    }
    return switch (request.path) {
      '/v1/contacts' || '/v1/conversations' => (200, '[]'),
      '/v1/me' => (
        200,
        jsonEncode({
          'account_id': 'c9dd6507-6b53-5ae5-ac19-c20d66804e6a',
          'display_name': 'Nour',
          'verified_business': false,
          'status': 'active',
          'consent_version': null,
        }),
      ),
      _ => _error(404, 'not_found'),
    };
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late _Server server;
  late MemoryPhone phone;
  late ServerBackend backend;
  late List<ServerMessage> messages;

  ServerBackend open() {
    final one = ServerBackend(
      url: 'https://edrak.example',
      phone: phone,
      version: () async => '0.1.0',
      adapter: server,
    );
    one.messages.listen(messages.add);
    addTearDown(one.close);
    return one;
  }

  setUp(() {
    server = _Server();
    phone = MemoryPhone();
    messages = [];
    backend = open();
  });

  Future<bool> signIn() =>
      backend.verifyEmail(email: 'nour@mail.example', code: '135790');

  Matcher refused(String code) =>
      throwsA(isA<BackendException>().having((one) => one.code, 'code', code));

  test('signs in and keeps only the refresh token on the phone', () async {
    expect(await ServerBackend.signedIn(phone), isFalse);
    expect(await signIn(), isTrue);
    expect(await ServerBackend.signedIn(phone), isTrue);
    expect(phone.values['refresh_token'], 'refresh-1');
    expect(phone.values.values, isNot(contains('access-1')));
    final sent = server.requests.first.body! as Map;
    expect(sent.keys, ['email', 'code', 'device']);
    final id = (sent['device'] as Map)['device_id'];
    await signIn();
    final again = server.requests.lastWhere((one) => one.body != null).body;
    expect(((again! as Map)['device'] as Map)['device_id'], id);
  });

  test('an old access token is renewed, once for many requests', () async {
    await signIn();
    server.access = 'something newer';
    await Future.wait([
      backend.contacts(),
      backend.profile(),
      backend.conversations(),
    ]);
    expect(server.paths.where((path) => path == '/v1/auth/refresh').length, 1);
    expect(phone.values['refresh_token'], 'refresh-2');
    expect(messages, isEmpty);
  });

  test('after a new start of the app the phone is still signed in', () async {
    await signIn();
    backend = open();
    expect((await backend.profile()).displayName, 'Nour');
    expect(phone.values['refresh_token'], 'refresh-2');
  });

  for (final (code, why) in [
    ('other_phone', SignedOutWhy.otherPhone),
    ('suspended', SignedOutWhy.suspended),
    ('deleted', SignedOutWhy.deleted),
    ('expired', SignedOutWhy.expired),
    ('something_new', SignedOutWhy.expired),
  ]) {
    test('signed out by the server: $code', () async {
      await signIn();
      server.closed = code;
      final both = [backend.contacts(), backend.profile()];
      for (final one in both) {
        await expectLater(one, refused('signed_out'));
      }
      await Future<void>.delayed(Duration.zero);
      expect(messages.cast<SignedOut>().map((one) => one.why), [why]);
      expect(await ServerBackend.signedIn(phone), isFalse);
      // Nothing more goes out for this account.
      final before = server.requests.length;
      await expectLater(backend.contacts(), refused('signed_out'));
      expect(server.requests.length, before);
    });
  }

  test('signing out works without a connection too', () async {
    await signIn();
    server.gone = true;
    await expectLater(backend.signOut(), throwsA(isA<OfflineException>()));
    expect(await ServerBackend.signedIn(phone), isFalse);
  });

  test('signing out tells the server which sign-in ends', () async {
    await signIn();
    await backend.signOut();
    expect(server.requests.last.path, '/v1/auth/logout');
    expect(server.requests.last.body, {'refresh': 'refresh-1'});
  });

  test('a renewal that comes back after signing out changes nothing', () async {
    await signIn();
    server.access = 'something newer';
    server.waits['/v1/auth/refresh'] = Completer<void>();
    final late = expectLater(backend.contacts(), refused('signed_out'));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(server.paths.last, '/v1/auth/refresh');
    await backend.signOut();
    server.waits['/v1/auth/refresh']!.complete();
    await late;
    expect(await ServerBackend.signedIn(phone), isFalse);
  });

  test(
    'no connection, and the answers of a server that is not there',
    () async {
      await signIn();
      server.gone = true;
      await expectLater(backend.contacts(), throwsA(isA<OfflineException>()));
      server.gone = false;
      server.special['/v1/contacts'] = (502, '<html>Bad gateway</html>');
      await expectLater(backend.contacts(), throwsA(isA<OfflineException>()));
      server.special['/v1/contacts'] = (
        200,
        '<html>Wi-Fi: sign in here</html>',
      );
      await expectLater(backend.contacts(), refused('server_error'));
      server.special['/v1/contacts'] = (200, '{"a": 1}');
      await expectLater(backend.contacts(), refused('server_error'));
      // The sign-in survives all of it.
      expect(await backend.contacts(), isEmpty);
    },
  );

  test('the reason and the time to wait', () async {
    server.special['/v1/auth/email/start'] = _Server._error(
      429,
      'too_many_tries',
      480,
    );
    await expectLater(
      backend.startEmail('nour@mail.example'),
      throwsA(
        isA<BackendException>()
            .having((one) => one.code, 'code', 'too_many_tries')
            .having(
              (one) => one.retryAfter,
              'wait',
              const Duration(minutes: 8),
            ),
      ),
    );
  });

  test('is online after the sign-in, and comes back by itself', () async {
    final seen = <bool>[];
    backend.online.addListener(() => seen.add(backend.online.value));
    backend.start();
    await Future<void>.delayed(Duration.zero);
    // Nobody has signed in, so nothing goes out.
    expect(server.requests, isEmpty);
    await signIn();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(seen, [true]);
    server.gone = true;
    await expectLater(backend.contacts(), throwsA(isA<OfflineException>()));
    expect(seen, [true, false]);
    server.gone = false;
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    expect(seen, [true, false, true]);
  });

  test('an email never stands in an address', () async {
    await signIn();
    await backend.startEmail('nour@mail.example');
    await expectLater(
      backend.findPerson('mona@mail.example'),
      refused('not_found'),
    );
    expect(server.paths.join(), isNot(contains('example')));
  });

  test('a closed account gets its page at the sign-in too', () {
    expect(
      closedAccountPage(const BackendException('suspended')),
      Routes.signedOut(SignedOutWhy.suspended),
    );
    expect(
      closedAccountPage(const BackendException('deleted')),
      Routes.signedOut(SignedOutWhy.deleted),
    );
    expect(closedAccountPage(const BackendException('code_wrong')), isNull);
  });
}
