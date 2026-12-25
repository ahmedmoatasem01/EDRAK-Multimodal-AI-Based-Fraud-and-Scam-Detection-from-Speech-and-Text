import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'package:edrak/config.dart';
import 'package:edrak/data/fake/fake_backend.dart';
import 'package:edrak/data/fake/scripted_person.dart';
import 'package:edrak/data/fake/scripts.dart';
import 'package:edrak/data/local/on_phone.dart';
import 'package:edrak/data/local/store.dart';
import 'package:edrak/data/repositories/backend.dart';
import 'package:edrak/data/repositories/server_backend.dart';

/// What time it is. Tests set another one.
final clockProvider = Provider<DateTime Function()>((_) => DateTime.now);

/// The script the dev menu picked.
final scriptProvider = NotifierProvider<ScriptChoice, Script>(ScriptChoice.new);

class ScriptChoice extends Notifier<Script> {
  @override
  Script build() => Script.normalChat;

  void play(Script script) => state = script;
}

/// The one door to the server. A new script starts a new back end.
final backendProvider = Provider<Backend>((ref) {
  if (!Config.fakeBackend) {
    final backend = ServerBackend(
      url: Config.serverUrl,
      phone: ref.watch(onPhoneProvider),
      version: () async => (await PackageInfo.fromPlatform()).version,
    );
    // A call started the app on an iPhone, and nobody sees it. It connects when the call is expected, or when somebody
    // opens it.
    final here = WidgetsBinding.instance.lifecycleState;
    if (defaultTargetPlatform == TargetPlatform.iOS &&
        here != AppLifecycleState.resumed &&
        here != AppLifecycleState.inactive) {
      backend.rest();
    }
    final life = AppLifecycleListener(
      onResume: backend.wake,
      onPause: backend.rest,
    );
    ref
      ..onDispose(life.dispose)
      ..onDispose(() => unawaited(backend.close()));
    return backend;
  }
  final backend = FakeBackend(
    ref.watch(scriptProvider),
    now: ref.watch(clockProvider),
  );
  ref.onDispose(() => unawaited(backend.close()));
  return backend;
});

/// With the fake back end: writes the lines of the protected person. The first page of the app keeps it alive.
final scriptedPersonProvider = Provider<void>((ref) {
  final backend = ref.watch(backendProvider);
  if (backend is! FakeBackend) return;
  final person = ScriptedPerson(
    backend,
    write: (conversationId, text) =>
        ref.read(storeProvider.notifier).send(conversationId, text),
  );
  ref.onDispose(person.close);
});
