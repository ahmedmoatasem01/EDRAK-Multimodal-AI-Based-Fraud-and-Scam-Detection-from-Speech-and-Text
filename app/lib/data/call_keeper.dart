import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:edrak/config.dart';
import 'package:edrak/data/backend_provider.dart';
import 'package:edrak/data/local/current_call.dart';
import 'package:edrak/data/local/on_phone.dart';
import 'package:edrak/data/local/store.dart';
import 'package:edrak/data/local/store_data.dart';
import 'package:edrak/data/models/values.dart';
import 'package:edrak/data/repositories/server_backend.dart';
import 'package:edrak/platform/call_phone.dart';
import 'package:edrak/texts.dart';

/// Tells the phone what happens in a call, and the store what the person did with it outside of the app. The app keeps
/// it alive.
final callKeeperProvider = Provider<void>((ref) {
  final phone = ref.watch(callPhoneProvider);
  final keeper = CallKeeper(
    phone: phone,
    store: () => ref.read(storeProvider.notifier),
    expect: (callId) => ref.read(backendProvider).expectCall(callId),
  );
  ref
    ..onDispose(keeper.close)
    // Weak: only looks when somebody else needs the store.
    ..listen(storeProvider, (_, data) => keeper.look(data), weak: true);
  final here = ref.watch(accountHereProvider);
  if (!here && !Config.fakeBackend) {
    unawaited(_nobody(phone, ref.watch(onPhoneProvider)));
  }
});

/// Nothing rings for somebody who signed out, also when the app was closed in the middle of that.
Future<void> _nobody(CallPhone phone, OnPhone small) async {
  if (!await ServerBackend.signedIn(small)) await phone.forget();
}

class CallKeeper {
  CallKeeper({
    required this._phone,
    required this._store,
    required this._expect,
  }) {
    _wishes = _phone.wishes.listen(_onWish);
  }

  final CallPhone _phone;
  final Store Function() _store;

  /// The app may rest, and then it has no connection.
  final void Function(String callId) _expect;
  late final StreamSubscription<(CallWish, String)> _wishes;

  /// Answered on the line of the notification, before the server told the app of the call.
  String? _answered;

  StoreData? _data;
  Map<String, CallerName>? _names;
  String? _call;
  Object? _told;
  bool _muted = false;

  /// The call whose notice was read, or given to our page to ask.
  String? _noticeOf;
  bool _speaks = false;

  void close() => unawaited(_wishes.cancel());

  static CallerName? _who(StoreData data, String chatId) {
    final chat = data.chats[chatId];
    final person = chat == null ? null : data.personOf(chat);
    return person == null ? null : (name: person.name, saved: person.saved);
  }

  void look(StoreData data) {
    final before = _data;
    _data = data;
    if (data.loaded &&
        (!(before?.loaded ?? false) ||
            !identical(before?.people, data.people) ||
            before?.chats.length != data.chats.length)) {
      _tellNames(data);
    }
    _tellCall(data);
    final call = data.call;
    if (call?.callId case final id?
        when id == _answered && call!.state == CallState.ringing) {
      _answered = null;
      // Not in the middle of a change of the store.
      scheduleMicrotask(_store().answerCall);
    }
  }

  void _tellNames(StoreData data) {
    final names = {for (final id in data.chats.keys) id: ?_who(data, id)};
    if (mapEquals(names, _names)) return;
    _names = names;
    unawaited(_phone.know(Config.serverUrl, names));
  }

  void _tellCall(StoreData data) {
    final call = data.call;
    final id = call == null || call.over ? null : call.callId;
    if (_call case final old? when old != id) {
      _call = _told = null;
      _muted = _speaks = false;
      _noticeOf = null;
      unawaited(_phone.end(old));
    }
    if (id == null) return;
    _call = id;
    final CurrentCall(:incoming, :state, :connectedAt, :conversationId) = call!;
    final who = _who(data, conversationId);
    final rings = incoming && state == CallState.ringing;
    final now = (rings, who, connectedAt);
    if (now != _told) {
      _told = now;
      unawaited(
        rings ? _phone.ring(id, who) : _phone.talk(id, who, since: connectedAt),
      );
    }
    if (_speaks && !call.noticeOpen) {
      _speaks = false;
      unawaited(_phone.hushNotice());
    }
    if (call.noticeOpen && _noticeOf != id) {
      _noticeOf = id;
      unawaited(_speakNotice(id, checks: data.checking.calls == PartState.on));
    }
    if (call.muted != _muted) {
      _muted = call.muted;
      unawaited(_phone.mute(id, on: _muted));
    }
  }

  /// Where our page cannot ask, hanging up means no (rule R3). The microphone opens only after the yes, as always.
  Future<void> _speakNotice(String id, {required bool checks}) async {
    _speaks = true;
    final heard = await _phone.speakNotice(
      id,
      checks ? Texts.noticeChecked : Texts.noticeNotChecked,
    );
    if (_noticeOf != id) return;
    _speaks = false;
    if (heard && (_data?.call?.noticeOpen ?? false)) {
      await _store().acceptNotice();
    }
  }

  void _onWish((CallWish, String) wish) {
    final (what, id) = wish;
    final call = _data?.call;
    final here = call != null && !call.over && call.callId == id;
    switch (what) {
      case CallWish.rings:
        _expect(id);
      case CallWish.muted || CallWish.unmuted:
        final muted = what == CallWish.muted;
        // The phone knows it already.
        _muted = muted;
        if (here && call.muted != muted) _store().switchMute();
      case CallWish.answered when here:
        unawaited(_store().answerCall());
      case CallWish.answered:
        _answered = id;
        _expect(id);
      case CallWish.declined || CallWish.hungUp when here:
        _store().endCall();
      case CallWish.declined:
        // The phone told the server itself.
        _store().forgetCall(id);
      case CallWish.hungUp:
        unawaited(_phone.end(id));
    }
  }
}
