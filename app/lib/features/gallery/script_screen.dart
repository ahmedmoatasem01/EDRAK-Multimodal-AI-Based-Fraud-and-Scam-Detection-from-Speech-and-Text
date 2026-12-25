import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:edrak/data/backend_provider.dart';
import 'package:edrak/data/fake/fake_backend.dart';
import 'package:edrak/data/fake/scripted_phone.dart';
import 'package:edrak/data/models/server_message.dart';
import 'package:edrak/data/models/values.dart';
import 'package:edrak/design/tokens.dart';
import 'package:edrak/design/typography.dart';

/// Shows what the fake back end sends while a script plays, line by line. The real screens replace it in phase 2.
class ScriptScreen extends ConsumerStatefulWidget {
  const ScriptScreen({super.key});

  @override
  ConsumerState<ScriptScreen> createState() => _ScriptScreenState();
}

class _ScriptScreenState extends ConsumerState<ScriptScreen> {
  late final _backend = ref.read(backendProvider) as FakeBackend;
  late final ScriptedPhone _phone;
  late final List<StreamSubscription<void>> _subscriptions;
  final _lines = <(String, Color)>[];
  final _items = <String>{};

  @override
  void initState() {
    super.initState();
    _phone = ScriptedPhone(_backend);
    _subscriptions = [
      _backend.messages.listen((message) {
        // An item comes again when the connection broke before the acknowledgement.
        if (message is ServerItem && !_items.add(message.itemId)) return;
        final line = _describe(message);
        if (line != null) setState(() => _lines.add(line));
      }),
      _backend.says.listen(
        (say) =>
            setState(() => _lines.add(('Me: ${say.text}', EdrakColours.ink))),
      ),
    ];
    _backend.start();
  }

  @override
  void dispose() {
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    unawaited(_phone.close());
    super.dispose();
  }

  static (String, Color)? _describe(ServerMessage message) => switch (message) {
    MessageItem(:final text, :final note) => (
      'Them: ${text ?? 'voice note, ${note!.durationS.round()} s'}',
      EdrakColours.ink,
    ),
    DecisionItem(:final decision) => (
      [
        decision.level.name,
        if (decision.checked == false) 'not checked',
        ?decision.reason?.template,
        if (decision.ui.sound) 'with sound',
      ].join(', '),
      switch (decision.level) {
        Level.safe => EdrakColours.ink2,
        Level.caution => EdrakColours.cautionText,
        Level.warn || Level.helpNow => EdrakColours.warnText,
      },
    ),
    CallUpdate(:final state, :final checked, :final endReason) => (
      [
        'call ${state.name}',
        if (state == CallState.connected) checked ? 'checked' : 'not checked',
        ?endReason?.name,
      ].join(', '),
      EdrakColours.ink2,
    ),
    PartsChanged(:final parts) => (
      'chat checks ${parts.chats.name}',
      EdrakColours.ink2,
    ),
    _ => null,
  };

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(EdrakSpace.screenSide),
        children: [
          Text(_backend.script.label, style: EdrakType.titleScreen600),
          const SizedBox(height: EdrakSpace.s8),
          ListenableBuilder(
            listenable: Listenable.merge([_backend.online, _backend.finished]),
            builder: (_, _) => Text(
              [
                _backend.online.value ? 'online' : 'offline',
                _backend.finished.value ? 'finished' : 'playing',
              ].join(', '),
              style: EdrakType.label400.copyWith(color: EdrakColours.ink2),
            ),
          ),
          for (final (text, colour) in _lines) ...[
            const SizedBox(height: EdrakSpace.s8),
            Text(text, style: EdrakType.body400.copyWith(color: colour)),
          ],
        ],
      ),
    ),
  );
}
