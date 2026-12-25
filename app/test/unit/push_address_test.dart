import 'dart:async';

import 'package:edrak/data/models/rest.dart';
import 'package:edrak/data/push_address.dart';
import 'package:edrak/data/repositories/backend.dart';
import 'package:edrak/platform/phone_access.dart';
import 'package:edrak/platform/pushes.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import '../still_store.dart';
import '../test_phone.dart';

class _Server extends Fake implements Backend {
  @override
  final ValueNotifier<bool> online = ValueNotifier(false);
  final told = <String>[];
  Exception? problem;

  @override
  Future<void> savePushAddress(PushAddress address) async {
    if (problem case final problem?) throw problem;
    final calls = address.voipToken == null ? '' : ' ${address.voipToken}';
    told.add('${address.pushToken} ${address.fullScreenOk}$calls');
  }
}

class _Pushes extends NoPushes {
  final given = StreamController<String>.broadcast();
  final asked = <String>[];
  bool works = true;

  @override
  Stream<String> get addresses => given.stream;

  @override
  Future<bool> start() async {
    asked.add('start');
    return works;
  }

  @override
  Future<bool> stop() async {
    asked.add('stop');
    return works;
  }

  @override
  Future<void> clear() async => asked.add('clear');
}

/// Task 5.7: the server hears where pushes reach this phone.
void main() {
  late _Server server;
  late _Pushes pushes;
  late MemoryPhone phone;
  late TestPhone access;
  late PushAddressKeeper keeper;
  late ValueNotifier<String?> calls;

  Future<void> begin({bool signedIn = true, String? known}) async {
    server = _Server();
    pushes = _Pushes();
    phone = MemoryPhone({
      if (signedIn) 'refresh_token': 'r',
      'push_address': ?known,
    });
    access = TestPhone();
    keeper = PushAddressKeeper(
      backend: server,
      pushes: pushes,
      phone: phone,
      access: access,
      calls: calls = ValueNotifier(null),
    );
    addTearDown(keeper.close);
    await keeper.begin();
    await pumpEventQueue();
  }

  test('nobody hears of a phone before the sign-in', () async {
    await begin(signedIn: false);
    expect(pushes.asked, ['clear']);
    expect(server.told, isEmpty);
  });

  test('after the sign-in the address goes to the server, once', () async {
    await begin();
    server.online.value = true;
    await pumpEventQueue();
    expect(pushes.asked, ['clear', 'start']);
    expect(server.told, isEmpty, reason: 'it is not known yet');
    pushes.given.add('one');
    await pumpEventQueue();
    expect(server.told, ['one false']);

    // The connection breaks and comes back.
    server.online
      ..value = false
      ..value = true;
    await pumpEventQueue();
    expect(server.told, ['one false']);
    expect(pushes.asked, ['clear', 'start']);
  });

  test(
    'a new address, or a new answer of the person, goes there too',
    () async {
      await begin(known: 'one');
      server.online.value = true;
      await pumpEventQueue();
      pushes.given.add('two');
      await pumpEventQueue();
      access.states[Access.fullScreen] = AccessState.on;
      keeper.resumed();
      await pumpEventQueue();
      expect(server.told, ['one false', 'two false', 'two true']);
      expect(phone.values['push_address'], 'two');
    },
  );

  test('an iPhone has a second address, for calls', () async {
    await begin(known: 'one');
    server.online.value = true;
    await pumpEventQueue();
    calls.value = 'ring';
    await pumpEventQueue();
    expect(server.told, ['one false', 'one false ring']);
  });

  test('what did not get through is told at the next connection', () async {
    await begin(known: 'one');
    pushes.works = false;
    server
      ..problem = const OfflineException()
      ..online.value = true;
    await pumpEventQueue();
    server.problem = const BackendException('server_error');
    keeper.resumed();
    await pumpEventQueue();
    expect(server.told, isEmpty);
    server.problem = null;
    server.online
      ..value = false
      ..value = true;
    await pumpEventQueue();
    expect(server.told, ['one false']);
    expect(pushes.asked.where((one) => one == 'start').length, greaterThan(2));
  });

  test(
    'signing out without a connection is made good at the next start',
    () async {
      await begin(known: 'one');
      pushes.works = false;
      await PushAddressKeeper.forget(pushes, phone);
      expect(phone.values['push_address'], 'one');

      await begin(signedIn: false, known: 'one');
      expect(pushes.asked, ['clear', 'stop']);
      expect(phone.values, isEmpty);
      // Nothing is left to do.
      await PushAddressKeeper.forget(pushes, phone);
      expect(pushes.asked, ['clear', 'stop']);
    },
  );
}
