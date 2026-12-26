import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:edrak/data/models/rest.dart';
import 'package:edrak/data/models/server_message.dart';
import 'package:edrak/data/models/values.dart';
import 'package:edrak/data/repositories/backend.dart';
import 'package:edrak/data/repositories/server_backend.dart';
import 'package:edrak/features/join/signed_in.dart';
import 'package:edrak/router.dart';
import 'package:flutter_test/flutter_test.dart';

import '../hand_backend.dart';
import '../memory_server.dart';
import '../still_store.dart';

void main() {
  late MemoryServer server;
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
    server = MemoryServer();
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

  test('a voice note goes out as a form and comes back as bytes', () async {
    await signIn();
    const note = NewNote(
      clientId: 'a',
      conversationId: 'b',
      durationS: 9.5,
      sha256: 'c',
    );
    server
      ..access = 'something newer'
      ..special['/v1/notes'] = MemoryServer.error(401, 'signed_out');
    // The first try is refused, because the token ended. A form cannot be sent twice.
    server.after['/v1/notes'] = (200, '{"event_id":"e","seq":3,"note_id":"n"}');
    final sent = await backend.sendNote(note, Uint8List(2000));
    expect((sent.eventId, sent.seq, sent.noteId), ('e', 3, 'n'));
    final asked = server.requests.where((one) => one.path == '/v1/notes');
    expect(asked.length, 2);
    expect(asked.last.body, {
      'client_id': 'a',
      'conversation_id': 'b',
      'duration_s': '9.5',
      'sha256': 'c',
      'audio': 2000,
    });

    server.special['/v1/notes/n/audio'] = (200, 'the sound');
    expect(String.fromCharCodes(await backend.noteAudio('n')), 'the sound');
    await expectLater(backend.noteAudio('n'), refused('not_found'));
    server.special['/v1/notes/n/received'] = (204, '');
    await backend.noteReceived('n');
    expect(server.requests.last.method, 'POST');
    server.gone = true;
    await expectLater(backend.noteAudio('n'), throwsA(isA<OfflineException>()));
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
    server.special['/v1/auth/email/start'] = MemoryServer.error(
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

  test('the newest decision of a chat, or none', () async {
    await signIn();
    const path = '/v1/conversations/c/protection';
    server.special[path] = (200, 'null');
    expect(await backend.protection('c'), isNull);
    server.special[path] = (
      200,
      jsonEncode(decision(3, Level.warn).decision.toJson()),
    );
    expect((await backend.protection('c'))?.level, Level.warn);
  });

  test('a report goes to the team, and a refused one says so', () async {
    await signIn();
    const report = Report(
      clientId: 'a',
      kind: ReportKind.person,
      reason: ReportReason.fakeIdentity,
      accountId: 'b',
    );
    server.special['/v1/reports'] = (200, '{"report_id":"r"}');
    await backend.report(report);
    expect(server.requests.last.method, 'POST');
    expect(server.requests.last.body, {
      'client_id': 'a',
      'kind': 'person',
      'reason': 'fake_identity',
      'account_id': 'b',
    });
    server.special['/v1/reports'] = MemoryServer.error(404, 'not_found');
    await expectLater(backend.report(report), refused('not_found'));
  });

  test('a test payment goes out without what was typed', () async {
    await signIn();
    server.special['/v1/sandbox/actions'] = (204, '');
    await backend.sandboxAction(
      const SandboxAction(
        clientId: 'a',
        conversationId: 'c',
        kind: SandboxKind.testPayment,
      ),
    );
    expect(server.requests.last.method, 'POST');
    expect(server.requests.last.body, {
      'client_id': 'a',
      'conversation_id': 'c',
      'kind': 'test_payment',
    });
    server.special['/v1/sandbox/actions'] = MemoryServer.error(
      404,
      'not_found',
    );
    await expectLater(
      backend.sandboxAction(
        const SandboxAction(
          clientId: 'b',
          conversationId: 'x',
          kind: SandboxKind.testCode,
        ),
      ),
      refused('not_found'),
    );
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
