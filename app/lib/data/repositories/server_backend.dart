import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'package:edrak/data/local/on_phone.dart';
import 'package:edrak/data/models/decision.dart';
import 'package:edrak/data/models/phone_message.dart';
import 'package:edrak/data/models/rest.dart';
import 'package:edrak/data/models/server_message.dart';
import 'package:edrak/data/models/values.dart';
import 'package:edrak/data/repositories/backend.dart';
import 'package:edrak/data/repositories/live_connection.dart';

/// The real server (Appendix C). Signing in, the profile and people work since task 4.9, the live connection since 5.1.
/// Messages came with tasks 5.3 to 5.6, warnings with 6.12, and calls with phase 7.
class ServerBackend implements Backend {
  /// [adapter] and [socket] are for tests.
  ServerBackend({
    required String url,
    required this._phone,
    required this._version,
    HttpClientAdapter? adapter,
    this._socket = WebSocketChannel.connect,
  }) : _live = _liveAddress(url),
       _http = Dio(
         BaseOptions(
           baseUrl: '$url/v1',
           connectTimeout: const Duration(seconds: 10),
           sendTimeout: const Duration(seconds: 15),
           receiveTimeout: const Duration(seconds: 15),
           responseType: ResponseType.bytes,
           followRedirects: false,
           validateStatus: (_) => true,
         ),
       ) {
    if (adapter != null) _http.httpClientAdapter = adapter;
  }

  /// How many seconds to wait before each new try without a connection.
  static const retryWaits = [1, 2, 4, 8, 16, 30];

  /// From then on a break is only a break.
  static const steadyAfter = Duration(seconds: 10);

  /// So long an app that left the screen waits for the answers to what it sent.
  static const lastAnswers = Duration(seconds: 10);

  /// So long an app that is back may need to connect before anybody reads "No connection".
  static const comeBack = Duration(seconds: 3);

  /// So long an expected call may need to show itself.
  static const callComes = Duration(minutes: 1);

  /// Whose sign-in this is. It stays after the sign-in ended, so that the same person finds the chats again.
  static const accountKey = 'account_id';
  static const _refreshKey = 'refresh_token';
  static const _deviceKey = 'device_id';

  /// The version of the live connection that this app speaks.
  static const _protocol = 1;

  static Uri _liveAddress(String url) {
    final server = Uri.parse('$url/v1/ws');
    return server.replace(scheme: server.isScheme('https') ? 'wss' : 'ws');
  }

  final OnPhone _phone;
  final Future<String> Function() _version;
  final Dio _http;
  final Uri _live;
  final WebSocketChannel Function(Uri address) _socket;
  final _online = ValueNotifier(false);
  final _messages = StreamController<ServerMessage>.broadcast();

  /// Lives 15 minutes, in the memory only.
  String? _access;
  Future<String>? _renewing;

  /// Grows with every sign-in and sign-out. An answer that belongs to an older one is thrown away.
  int _turn = 0;

  /// Signed out. The token may still lie on the phone for a moment, but nobody uses it any more.
  bool _out = false;
  bool _started = false;
  bool _closed = false;

  /// From the hello on. Only one that is ready takes messages.
  LiveConnection? _connection;
  bool _connecting = false;
  bool _wanted = false;
  Timer? _retry;
  int _tries = 0;

  /// The last connection was ready, and has not lasted for [steadyAfter]. When something that this phone sends breaks
  /// it, the next one breaks too. So it waits longer each time, also when requests get through.
  bool _shaky = false;
  Timer? _steady;

  /// The app is not on the screen. See [rest].
  bool _resting = false;
  Timer? _letGo;
  Timer? _patience;

  /// The app is behind another one, or the phone is locked. During a call it does not [rest].
  bool _away = false;

  /// The call of this phone, from its first ring to its end. Also after a request: the message can be later.
  String? _call;
  Timer? _expected;

  /// Messages of this phone that the server has not answered yet.
  final _unanswered = <String>{};

  /// Whether somebody signed in on this phone and did not sign out.
  static Future<bool> signedIn(OnPhone phone) async =>
      await phone.read(_refreshKey) != null;

  // --- The connection ---

  @override
  ValueListenable<bool> get online => _online;

  @override
  Stream<ServerMessage> get messages => _messages.stream;

  @override
  void start() {
    if (_started) return;
    _started = true;
    unawaited(_connect());
  }

  /// The app is in front again, or the network may be back: does not wait for the next try.
  void wake() {
    _away = false;
    _letGo?.cancel();
    if (_resting) {
      _resting = false;
      if (_connection == null && _online.value) {
        _patience = Timer(comeBack, () => _online.value = false);
      }
    }
    _tries = 0;
    _shaky = false;
    if (_connection case final here?) {
      here.ping();
    } else {
      unawaited(_connect());
    }
  }

  /// The app left the screen. It gives the connection up, because the server sends a push only to a phone that is not
  /// connected, and nobody sees what comes in now. What was just sent still gets its answer.
  ///
  /// [online] stays as it is: when the app is back in a moment, nobody reads "No connection" for nothing.
  ///
  /// During a call it stays: a warning must reach the person at once, also with another app open (rule R4).
  void rest() {
    _away = true;
    if (_resting || _call != null) return;
    _resting = true;
    _patience?.cancel();
    if (_unanswered.isEmpty) return _hangUp();
    _letGo = Timer(lastAnswers, _hangUp);
  }

  @override
  void expectCall(String callId) {
    if (_call != null) return;
    _call = callId;
    _resting = false;
    _letGo?.cancel();
    _tries = 0;
    if (_connection == null) unawaited(_connect());
    // The call can be over before the connection is there, and then no message comes about it.
    _expected = Timer(callComes, () => _callIs(callId, CallState.ended));
  }

  void _hangUp() {
    _letGo?.cancel();
    _retry?.cancel();
    _steady?.cancel();
    _shaky = false;
    _connection?.close();
    _connection = null;
  }

  void _callIs(String id, CallState state) {
    _expected?.cancel();
    if (state != CallState.ended) {
      _call = id;
    } else if (_call == id) {
      _call = null;
      if (_away) rest();
    }
  }

  void _answered(String? clientId) {
    _unanswered.remove(clientId);
    if (_resting && _unanswered.isEmpty) _hangUp();
  }

  Future<void> _connect() async {
    _wanted = true;
    if (_connecting) return;
    _connecting = true;
    // Somebody can sign in while it connects. Then it looks again.
    while (_wanted) {
      _wanted = false;
      await _open(_turn);
    }
    _connecting = false;
  }

  Future<void> _open(int turn) async {
    _retry?.cancel();
    if (!_started || _closed || _out || _resting || _connection != null) return;
    if (await _phone.read(_refreshKey) == null) return;
    final known = _access;
    final Hello hello;
    try {
      final token = known ?? await _renew();
      final device = await _device();
      hello = Hello(
        token: token,
        deviceId: device.deviceId,
        appVersion: device.appVersion,
        protocol: _protocol,
      );
    } on OfflineException {
      return _planNext(turn);
    } on BackendException {
      // Signed out: then the turn is another one. Anything else is trouble of the server.
      return _planNext(turn);
    }
    if (turn != _turn || _closed || _resting) return;
    var refused = false;
    var ready = false;
    _connection = LiveConnection(
      _socket(_live),
      hello: hello,
      onMessage: (message) {
        switch (message) {
          case Ready():
            ready = true;
            if (!_shaky) _tries = 0;
            _shaky = true;
            _steady = Timer(steadyAfter, () => _shaky = false);
            _patience?.cancel();
            // After a rest it is a new connection too, and the store must hear of it.
            if (_online.value) _online.value = false;
            _online.value = true;
          case SignedOut():
            unawaited(_signedOut(turn, message));
            return;
          case ServerError(:final error) when error.code == 'signed_out':
            // The access token is too old. The next hello gets a new one.
            refused = true;
            if (identical(_access, hello.token)) _access = null;
          default:
            break;
        }
        // Nobody would see it. Without an answer the server sends it again, and a push.
        if (_resting && message is ServerItem) return;
        if (!_closed) _messages.add(message);
        if (message case CallUpdate(:final callId, :final state)) {
          _callIs(callId, state);
        }
        if (message case Accepted(:final clientId)) _answered(clientId);
        if (message case Rejected(:final clientId)) _answered(clientId);
      },
      onEnd: () {
        _connection = null;
        _unanswered.clear();
        _steady?.cancel();
        if (!ready) _shaky = false;
        // Once at once: a token that was made just now and is refused too is no reason to hurry.
        if (refused && known != null) {
          unawaited(_connect());
        } else {
          _online.value = false;
          _planNext(turn);
        }
      },
    );
  }

  /// Waits a little longer after each failure.
  void _planNext(int turn) {
    if (turn != _turn || _closed) return;
    _patience?.cancel();
    if (!_resting) _online.value = false;
    final wait = retryWaits[_tries.clamp(0, retryWaits.length - 1)];
    _tries++;
    _retry?.cancel();
    _retry = Timer(Duration(seconds: wait), () => unawaited(_connect()));
  }

  void _drop() {
    _connection?.close();
    _connection = null;
    _retry?.cancel();
    _steady?.cancel();
    _letGo?.cancel();
    _patience?.cancel();
    _unanswered.clear();
    _call = null;
    _expected?.cancel();
    _shaky = false;
    _tries = 0;
    if (!_closed) _online.value = false;
  }

  /// The end of a request says something about the connection too.
  void _reached({required bool yes}) {
    if (!yes) {
      _connection?.ping();
    } else if (_connection == null && !_shaky) {
      unawaited(_connect());
    }
  }

  @override
  Future<void> close() async {
    _closed = true;
    _turn++;
    _drop();
    _http.close(force: true);
    await _messages.close();
  }

  /// False without a connection. Then the store keeps it and sends it again.
  @override
  bool send(PhoneMessage message) {
    final connection = _connection;
    if (connection == null || !connection.isReady) return false;
    if (message is SendMessage &&
        message.text.runes.length > SendMessage.maxLength) {
      // The chat box counts what looks like one letter. An emoji can be many, and a server that gets too much ends the
      // connection, again after every new start.
      _messages.add(
        Rejected(clientId: message.clientId, code: RejectCode.tooLong),
      );
      return true;
    }
    final sent = connection.send(message);
    if (sent && message is SendMessage) _unanswered.add(message.clientId);
    return sent;
  }

  // --- Requests ---

  /// A request with the access token. When the token is too old, it is renewed once.
  Future<Object?> _ask(
    String method,
    String path, [
    Object? body,
    bool isSound = false,
  ]) async {
    final token = _access ?? await _renew();
    try {
      return await _send(
        method,
        path,
        body: body,
        token: token,
        isSound: isSound,
      );
    } on _TokenRefused {
      if (identical(_access, token)) _access = null;
      // The renewal also says why, when this phone was signed out.
      final next = _access ?? await _renew();
      try {
        return await _send(
          method,
          path,
          body: body,
          token: next,
          isSound: isSound,
        );
      } on _TokenRefused {
        throw const BackendException('signed_out');
      }
    }
  }

  /// With [isSound] the answer is the bytes themselves, not JSON. A voice note goes out as a form.
  Future<Object?> _send(
    String method,
    String path, {
    Object? body,
    String? token,
    bool isSound = false,
  }) async {
    final Response<List<int>> answer;
    try {
      answer = await _http.request<List<int>>(
        path,
        data: switch (body) {
          null => null,
          _Upload() => body.form,
          _ => jsonEncode(body),
        },
        options: Options(
          method: method,
          sendTimeout: body is _Upload ? _uploadTime : null,
          contentType: switch (body) {
            null => null,
            _Upload() => Headers.multipartFormDataContentType,
            _ => Headers.jsonContentType,
          },
          headers: {if (token != null) 'Authorization': 'Bearer $token'},
        ),
      );
    } on DioException {
      // Its text holds the whole request, so it goes no further.
      if (token != null) _reached(yes: false);
      throw const OfflineException();
    }
    final status = answer.statusCode ?? 0;
    // From the machine in front of a server that is not there.
    if (status == 502 || status == 503 || status == 504) {
      if (token != null) _reached(yes: false);
      throw const OfflineException();
    }
    final data = answer.data ?? const <int>[];
    if (isSound && status == 200) {
      _reached(yes: true);
      return data is Uint8List ? data : Uint8List.fromList(data);
    }
    final Object? content;
    try {
      final text = utf8.decode(data);
      content = text.isEmpty ? null : jsonDecode(text);
    } on FormatException {
      throw const BackendException('server_error');
    }
    if (status >= 200 && status < 300) {
      if (token != null) _reached(yes: true);
      return content;
    }
    final (code, wait) = switch (content) {
      {'error': {'code': final String code, 'retry_after_s': final num wait}} =>
        (code, wait),
      _ => ('server_error', 0),
    };
    if (status == 401 && token != null) throw const _TokenRefused();
    if (status == 401 && path == _refreshPath) throw _SignedOutByServer(code);
    throw BackendException(
      code,
      retryAfter: Duration(milliseconds: (wait * 1000).round()),
    );
  }

  static const _refreshPath = '/auth/refresh';

  /// Many requests can find out together that the token ended. They all wait for one renewal.
  Future<String> _renew() =>
      _renewing ??= _renewNow().whenComplete(() => _renewing = null);

  Future<String> _renewNow() async {
    final turn = _turn;
    final refresh = await _phone.read(_refreshKey);
    if (refresh == null || _out) throw const BackendException('signed_out');
    final Tokens tokens;
    try {
      tokens = Tokens.fromJson(
        _map(await _send('POST', _refreshPath, body: {'refresh': refresh})),
      );
    } on _SignedOutByServer catch (answer) {
      await _signedOut(turn, SignedOut(why: _why(answer.why)));
      throw const BackendException('signed_out');
    }
    if (turn != _turn) throw const BackendException('signed_out');
    // First kept, then used: the old one works only for a minute more (rule R1).
    await _phone.write(_refreshKey, tokens.refresh);
    return _access = tokens.access;
  }

  static SignedOutWhy _why(String code) => switch (code) {
    'other_phone' => SignedOutWhy.otherPhone,
    'suspended' => SignedOutWhy.suspended,
    'deleted' => SignedOutWhy.deleted,
    _ => SignedOutWhy.expired,
  };

  /// The server ended this sign-in. It can say so twice, on the connection and in an answer.
  Future<void> _signedOut(int turn, SignedOut message) async {
    if (turn != _turn) return;
    await _forget();
    if (!_closed) _messages.add(message);
  }

  Future<void> _forget() async {
    _turn++;
    _out = true;
    _access = null;
    _drop();
    await _phone.write(_refreshKey, null);
  }

  static Map<String, dynamic> _map(Object? content) =>
      content is Map<String, dynamic>
      ? content
      : throw const BackendException('server_error');

  static List<T> _list<T>(
    Object? content,
    T Function(Map<String, dynamic>) read,
  ) => content is List
      ? [for (final one in content) read(_map(one))]
      : throw const BackendException('server_error');

  /// The parts that come with later phases.
  Future<T> _notYet<T>() async => throw const BackendException('not_yet');

  // --- Signing in ---

  /// The phone keeps its id, also for the next account.
  Future<Device> _device() async {
    var id = await _phone.read(_deviceKey);
    if (id == null) await _phone.write(_deviceKey, id = const Uuid().v4());
    return Device(
      deviceId: id,
      platform: defaultTargetPlatform == TargetPlatform.iOS
          ? DevicePlatform.ios
          : DevicePlatform.android,
      appVersion: await _version(),
    );
  }

  Future<bool> _signIn(String path, Object body) async {
    final answer = SignedIn.fromJson(
      _map(await _send('POST', path, body: body)),
    );
    _turn++;
    _drop();
    _access = answer.access;
    await _phone.write(accountKey, answer.accountId);
    await _phone.write(_refreshKey, answer.refresh);
    _out = false;
    unawaited(_connect());
    return answer.isNew;
  }

  @override
  Future<void> startEmail(String email) =>
      _send('POST', '/auth/email/start', body: EmailStart(email: email));

  @override
  Future<bool> verifyEmail({
    required String email,
    required String code,
    String? invite,
  }) async => _signIn(
    '/auth/email/verify',
    EmailVerify(
      email: email,
      code: code,
      invite: invite,
      device: await _device(),
    ),
  );

  @override
  Future<bool> signInWithGoogle({
    required String idToken,
    String? invite,
  }) async => _signIn(
    '/auth/google',
    GoogleSignIn(idToken: idToken, invite: invite, device: await _device()),
  );

  /// The phone forgets the account in any case, also without a connection.
  @override
  Future<void> signOut() async {
    final refresh = await _phone.read(_refreshKey);
    await _forget();
    if (refresh == null) return;
    await _send('POST', '/auth/logout', body: {'refresh': refresh});
  }

  // --- Me ---

  @override
  Future<Profile> profile() async =>
      Profile.fromJson(_map(await _ask('GET', '/me')));

  @override
  Future<Profile> changeName(String displayName) async => Profile.fromJson(
    _map(await _ask('PATCH', '/me', NameChange(displayName: displayName))),
  );

  @override
  Future<Profile> consent(String version) async => Profile.fromJson(
    _map(
      await _ask(
        'POST',
        '/me/consent',
        Consent(version: version, ageOk: true, accepted: true),
      ),
    ),
  );

  @override
  Future<void> savePushAddress(PushAddress address) =>
      _ask('PUT', '/me/device', address);

  @override
  Future<void> deleteAccount() async {
    await _ask('DELETE', '/me');
    await _forget();
  }

  // --- People ---

  @override
  Future<List<Contact>> contacts() async =>
      _list(await _ask('GET', '/contacts'), Contact.fromJson);

  @override
  Future<Person> findPerson(String email) async => Person.fromJson(
    _map(await _ask('POST', '/contacts/find', EmailStart(email: email))),
  );

  @override
  Future<Contact> saveContact(NewContact contact) async =>
      Contact.fromJson(_map(await _ask('POST', '/contacts', contact)));

  @override
  Future<Contact> renameContact(String accountId, String savedName) async =>
      Contact.fromJson(
        _map(
          await _ask(
            'PATCH',
            '/contacts/$accountId',
            SavedNameChange(savedName: savedName),
          ),
        ),
      );

  @override
  Future<Contact> removeContact(String accountId) async =>
      Contact.fromJson(_map(await _ask('DELETE', '/contacts/$accountId')));

  @override
  Future<void> block(String accountId, [Block fromWarning = const Block()]) =>
      _ask('PUT', '/blocks/$accountId', fromWarning);

  @override
  Future<void> unblock(String accountId) =>
      _ask('DELETE', '/blocks/$accountId');

  @override
  Future<List<Conversation>> conversations() async =>
      _list(await _ask('GET', '/conversations'), Conversation.fromJson);

  @override
  Future<Conversation> openConversation(String accountId) async =>
      Conversation.fromJson(
        _map(
          await _ask(
            'POST',
            '/conversations',
            OpenConversation(accountId: accountId),
          ),
        ),
      );

  @override
  Future<ServerConfig> config() async =>
      ServerConfig.fromJson(_map(await _send('GET', '/config')));

  // --- Voice notes ---

  /// A megabyte needs its time on a slow network. The server waits as long.
  static const _uploadTime = Duration(minutes: 3);

  @override
  Future<SentNote> sendNote(NewNote note, Uint8List audio) async =>
      SentNote.fromJson(
        _map(await _ask('POST', '/notes', _Upload(note, audio))),
      );

  @override
  Future<Uint8List> noteAudio(String noteId) async =>
      (await _ask('GET', '/notes/$noteId/audio', null, true))! as Uint8List;

  @override
  Future<void> noteReceived(String noteId) =>
      _ask('POST', '/notes/$noteId/received');

  @override
  Future<Decision?> protection(String conversationId) async =>
      switch (await _ask('GET', '/conversations/$conversationId/protection')) {
        null => null,
        final answer => Decision.fromJson(_map(answer)),
      };

  // --- Calls ---

  @override
  Future<StartedCall> startCall(NewCall call) async {
    final started = StartedCall.fromJson(
      _map(await _ask('POST', '/calls', call)),
    );
    _callIs(started.callId, started.state);
    return started;
  }

  Future<CallState> _tell(String callId, String what, [Object? body]) async {
    final answer = CallStateAnswer.fromJson(
      _map(await _ask('POST', '/calls/$callId/$what', body)),
    );
    _callIs(callId, answer.state);
    return answer.state;
  }

  @override
  Future<CallState> answerCall(String callId) => _tell(callId, 'answer');

  @override
  Future<CallState> declineCall(String callId) => _tell(callId, 'decline');

  @override
  Future<CallState> cancelCall(String callId) => _tell(callId, 'cancel');

  @override
  Future<CallState> endCall(String callId) => _tell(callId, 'end');

  @override
  Future<CallState> acceptNotice(String callId, {required bool accept}) =>
      _tell(callId, 'notice', CallNotice(accept: accept));

  @override
  Future<CallAccess> joinCall(String callId) async =>
      CallAccess.fromJson(_map(await _ask('POST', '/calls/$callId/join')));

  @override
  Future<CallInfo> callInfo(String callId) async {
    final info = CallInfo.fromJson(_map(await _ask('GET', '/calls/$callId')));
    _callIs(callId, info.state);
    return info;
  }

  @override
  Future<void> report(Report report) => _ask('POST', '/reports', report);

  // --- Later phases ---

  @override
  Future<void> sandboxAction(SandboxAction action) => _notYet();
}

class _TokenRefused implements Exception {
  const _TokenRefused();
}

class _SignedOutByServer implements Exception {
  const _SignedOutByServer(this.why);

  final String why;
}

class _Upload {
  const _Upload(this.note, this.audio);

  final NewNote note;
  final Uint8List audio;

  /// A form can be sent only once, so every try gets a new one.
  FormData get form => FormData.fromMap({
    for (final MapEntry(:key, :value) in note.toJson().entries) key: '$value',
    'audio': MultipartFile.fromBytes(
      audio,
      filename: 'note.m4a',
      contentType: DioMediaType('audio', 'mp4'),
    ),
  });
}
