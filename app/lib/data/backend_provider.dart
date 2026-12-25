import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:edrak/config.dart';
import 'package:edrak/data/fake/fake_backend.dart';
import 'package:edrak/data/fake/scripts.dart';
import 'package:edrak/data/repositories/backend.dart';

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
    throw UnsupportedError('The real back end comes with task 4.9');
  }
  final backend = FakeBackend(ref.watch(scriptProvider));
  ref.onDispose(() => unawaited(backend.close()));
  return backend;
});
