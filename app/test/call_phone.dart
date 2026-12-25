import 'dart:async';

import 'package:edrak/platform/call_phone.dart';
import 'package:flutter/foundation.dart';

/// The phone around the app, as far as calls go, in the memory of the test.
class TestCallPhone implements CallPhone {
  final given = StreamController<(CallWish, String)>(sync: true);

  /// Everything that the app told the phone.
  final did = <String>[];

  static String _name(CallerName? who) =>
      who == null ? 'nobody' : '${who.name}${who.saved ? '' : '?'}';

  @override
  Stream<(CallWish, String)> get wishes => given.stream;

  /// Null as on Android.
  @override
  ValueNotifier<bool>? sound;

  @override
  final address = ValueNotifier<String?>(null);

  @override
  Future<void> mute(String callId, {required bool on}) async =>
      did.add('mute $callId $on');

  @override
  Future<void> know(String server, Map<String, CallerName> names) async =>
      did.add('know ${names.values.map(_name).join(', ')}');

  @override
  Future<void> forget() async => did.add('forget');

  @override
  Future<void> ring(String callId, CallerName? who) async =>
      did.add('ring $callId ${_name(who)}');

  @override
  Future<void> talk(String callId, CallerName? who, {DateTime? since}) async =>
      did.add('talk $callId ${_name(who)}${since == null ? '' : ' since'}');

  @override
  Future<void> end(String callId) async => did.add('end $callId');

  /// What comes back when the person heard the notice, or not. Null: our page asks.
  Completer<bool>? heard;

  @override
  Future<bool> speakNotice(String callId, String text) async {
    if (heard == null) return false;
    did.add('speak $text');
    return heard!.future;
  }

  @override
  Future<void> hushNotice() async => did.add('hush');

  @override
  Future<void> showCall() async => did.add('show');

  @override
  Future<void> leaveCall({required bool ask}) async => did.add('leave $ask');

  @override
  Future<void> hide() async => did.add('hide');
}
