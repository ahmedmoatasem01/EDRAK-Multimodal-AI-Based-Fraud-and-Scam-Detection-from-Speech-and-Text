import 'dart:async';

import 'package:edrak/data/fake/fake_backend.dart';

/// Writes the lines of the protected person in a script through [write], as if they had typed them. A call they answer
/// themself.
class ScriptedPerson {
  ScriptedPerson(
    FakeBackend backend, {
    required void Function(String conversationId, String text) write,
  }) : _says = backend.says.listen(
         (say) => write(say.conversationId, say.text),
       );

  final StreamSubscription<void> _says;

  void close() => unawaited(_says.cancel());
}
