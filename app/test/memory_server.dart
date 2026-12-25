import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

typedef ServerRequest = ({
  String method,
  String path,
  Object? body,
  String? token,
});

/// A server in memory. It knows which tokens are good now.
class MemoryServer implements HttpClientAdapter {
  final requests = <ServerRequest>[];
  String access = 'access-1';
  String refresh = 'refresh-1';
  int number = 1;

  /// Why every refresh token is refused.
  String? closed;
  bool gone = false;

  /// The next answers for a path, before the usual one.
  final special = <String, (int, String)>{};

  /// The answers after those, for a path that this server does not know.
  final after = <String, (int, String)>{};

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
      body: switch (options.data) {
        null => null,
        final FormData form => {
          for (final MapEntry(:key, :value) in form.fields) key: value,
          'audio': form.files.single.value.length,
        },
        final data => jsonDecode(data as String),
      },
      token: token?.replaceFirst('Bearer ', ''),
    );
    requests.add(request);
    await waits[request.path]?.future;
    if (gone) throw const SocketException('no route');
    final (status, text) = special.remove(request.path) ?? _answer(request);
    return ResponseBody.fromString(text, status);
  }

  static (int, String) error(int status, String code, [int wait = 0]) => (
    status,
    jsonEncode({
      'error': {'code': code, 'retry_after_s': wait},
    }),
  );

  (int, String) _answer(ServerRequest request) {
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
        if (closed case final why?) return error(401, why);
        if ((request.body! as Map)['refresh'] != refresh) {
          return error(401, 'expired');
        }
        number++;
        access = 'access-$number';
        refresh = 'refresh-$number';
        return (200, jsonEncode({'access': access, 'refresh': refresh}));
    }
    if (request.token != access || closed != null) {
      return error(401, closed ?? 'signed_out');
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
      _ => after[request.path] ?? error(404, 'not_found'),
    };
  }

  @override
  void close({bool force = false}) {}

  // --- The live connection ---

  /// Every connection that a phone opened.
  final sockets = <MemorySocket>[];

  /// Nobody answers a hello any more, as on a lost network.
  bool silent = false;

  /// Every hello is refused, also with a good token.
  bool refuses = false;

  WebSocketChannel connect(Uri address) {
    final socket = MemorySocket(this, address);
    sockets.add(socket);
    if (gone) scheduleMicrotask(socket.breakDown);
    return socket;
  }

  /// The messages that it stored, by `client_id`.
  final stored = <String, Map<String, dynamic>>{};

  /// It stores a message, but the answer gets lost with the connection.
  bool losesAnswers = false;

  void _hear(MemorySocket from, Map<String, dynamic> message) {
    if (silent || gone) return;
    switch (message['type']) {
      case 'message.send':
        final id = message['client_id'] as String;
        final event = stored.putIfAbsent(
          id,
          () => {...message, 'seq': stored.length + 1},
        );
        if (losesAnswers) return from.end();
        from.say({
          'type': 'accepted',
          'client_id': id,
          'event_id': 'event-$id',
          'seq': event['seq'],
          'at': 1766655661.5,
        });
      case 'hello'
          when message['token'] == access && closed == null && !refuses:
        from.say({
          'type': 'ready',
          'account_id': 'c9dd6507-6b53-5ae5-ac19-c20d66804e6a',
          'server_time': 1766655660.5,
        });
      case 'hello':
        from
          ..say(
            closed == null
                ? {
                    'type': 'error',
                    'error': {'code': 'signed_out', 'retry_after_s': 0},
                  }
                : {'type': 'signed_out', 'why': closed},
          )
          ..end();
      case 'ping':
        from.say({'type': 'pong'});
    }
  }
}

/// The server's side of one live connection.
class MemorySocket extends Fake implements WebSocketChannel {
  MemorySocket(this._server, this.address);

  final MemoryServer _server;
  final Uri address;

  /// What the phone sent.
  final heard = <Map<String, dynamic>>[];

  /// The phone closed it.
  bool closedByPhone = false;
  final _toPhone = StreamController<Object?>();

  List<Object?> get types => [for (final one in heard) one['type']];

  void say(Map<String, dynamic> message) => sayText(jsonEncode(message));

  void sayText(Object? text) => _toPhone.add(text);

  void end() => unawaited(_toPhone.close());

  void breakDown() {
    _toPhone.addError(const SocketException('no route'));
    end();
  }

  @override
  Future<void> get ready async {
    if (_server.gone) throw const SocketException('no route');
  }

  @override
  Stream<Object?> get stream => _toPhone.stream;

  @override
  late final WebSocketSink sink = _MemorySink(this);
}

class _MemorySink extends Fake implements WebSocketSink {
  _MemorySink(this._socket);

  final MemorySocket _socket;

  @override
  void add(Object? data) {
    final message = jsonDecode(data! as String) as Map<String, dynamic>;
    _socket.heard.add(message);
    _socket._server._hear(_socket, message);
  }

  /// Never answers, as on a lost network.
  @override
  Future<void> close([int? code, String? reason]) {
    _socket.closedByPhone = true;
    return Completer<void>().future;
  }
}
