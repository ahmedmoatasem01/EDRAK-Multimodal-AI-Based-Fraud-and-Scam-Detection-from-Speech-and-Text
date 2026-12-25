import 'dart:async';
import 'dart:convert';

import 'package:web_socket_channel/web_socket_channel.dart';

import 'package:edrak/data/models/phone_message.dart';
import 'package:edrak/data/models/server_message.dart';

/// One live connection, from the hello to the end (Appendix C). It never comes back: the back end opens the next one.
class LiveConnection {
  /// [onMessage] gets everything the server says, except its answers to a ping. [onEnd] comes once, whatever the reason,
  /// but not after [close].
  LiveConnection(
    this._socket, {
    required Hello hello,
    required this._onMessage,
    required this._onEnd,
  }) {
    _socket.stream.listen(
      _take,
      onError: (Object _) => _end(),
      onDone: _end,
      cancelOnError: true,
    );
    // It says "refused" or "no network", and holds the address. The end of the stream tells the same.
    _socket.ready.ignore();
    _send(hello);
    _expectAnswer();
  }

  /// The server closes a connection on which nothing came for 60 seconds.
  static const pingEvery = Duration(seconds: 25);

  /// So long an answer may take before the connection counts as gone. A phone notices a lost network late or never.
  static const patience = Duration(seconds: 10);

  final WebSocketChannel _socket;
  final void Function(ServerMessage) _onMessage;
  final void Function() _onEnd;
  Timer? _nextPing;
  Timer? _late;
  bool _ready = false;
  bool _ended = false;

  /// The server let this phone in.
  bool get isReady => _ready && !_ended;

  /// False when the server is not there, or has not let this phone in yet.
  bool send(PhoneMessage message) {
    if (!isReady) return false;
    _send(message);
    return true;
  }

  /// Asks whether the server is still there. Without an answer the connection ends.
  void ping() {
    if (send(const Ping())) _expectAnswer();
  }

  /// Ends it from this side.
  void close() {
    if (_ended) return;
    _ended = true;
    _nextPing?.cancel();
    _late?.cancel();
    // On a dead network the end of the closing never comes, so nobody waits for it.
    _socket.sink.close().ignore();
  }

  void _end() {
    if (_ended) return;
    close();
    _onEnd();
  }

  void _send(PhoneMessage message) => _socket.sink.add(jsonEncode(message));

  void _expectAnswer() => _late ??= Timer(patience, _end);

  void _take(Object? content) {
    if (_ended) return;
    // Whatever comes shows that the server is there.
    _late?.cancel();
    _late = null;
    final message = _read(content);
    if (message is Ready && !_ready) {
      _ready = true;
      _nextPing = Timer.periodic(pingEvery, (_) => ping());
    }
    if (message != null && message is! Pong) _onMessage(message);
  }

  /// Null for something this app cannot read. A newer server may send it.
  static ServerMessage? _read(Object? content) {
    try {
      final json = jsonDecode(content! as String);
      return json is Map<String, dynamic> ? ServerMessage.parse(json) : null;
    } on Object {
      return null;
    }
  }
}
