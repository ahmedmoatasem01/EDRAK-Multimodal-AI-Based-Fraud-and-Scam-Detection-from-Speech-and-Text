import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:edrak/data/backend_provider.dart';
import 'package:edrak/data/local/on_phone.dart';
import 'package:edrak/features/help/help_steps.dart';

final helpTicksProvider = NotifierProvider<HelpTicks, Map<String, DateTime>>(
  HelpTicks.new,
);

/// Which steps of Help now are done, and since when. They stay on the phone (rule R10) and hold as long as Help now does:
/// after a new mistake in the same chat no step may look done.
class HelpTicks extends Notifier<Map<String, DateTime>> {
  static const holds = Duration(hours: 48);
  static const _key = 'help_ticks';

  late OnPhone _phone;
  bool _read = false;
  Future<void> _writing = Future.value();

  @override
  Map<String, DateTime> build() {
    _phone = ref.watch(onPhoneProvider);
    _read = false;
    unawaited(_load());
    return const {};
  }

  static String _name(String conversationId, HelpRow row) =>
      '$conversationId ${row.ask.name} ${row.step.name}';

  bool isDone(String conversationId, HelpRow row) =>
      _holds(state[_name(conversationId, row)]);

  bool _holds(DateTime? since) =>
      since != null && ref.read(clockProvider)().difference(since) < holds;

  void mark(String conversationId, HelpRow row, {required bool done}) {
    final name = _name(conversationId, row);
    state = {
      for (final MapEntry(:key, :value) in state.entries)
        if (key != name) key: value,
      if (done) name: ref.read(clockProvider)(),
    };
    if (_read) _save();
  }

  /// The account leaves this phone.
  Future<void> forget() async {
    state = const {};
    await (_writing = _writing.then((_) => _phone.write(_key, null)));
  }

  Future<void> _load() async {
    final text = await _phone.read(_key);
    if (!ref.mounted) return;
    _read = true;
    final marked = state;
    state = {
      for (final MapEntry(:key, :value) in _decode(text).entries)
        if (_holds(value)) key: value,
      ...marked,
    };
    if (marked.isNotEmpty) _save();
  }

  static Map<String, DateTime> _decode(String? text) {
    if (text == null) return const {};
    try {
      return {
        for (final MapEntry(:key, :value)
            in (jsonDecode(text) as Map<String, dynamic>).entries)
          key: DateTime.parse(value as String),
      };
    } on FormatException {
      return const {};
    }
  }

  /// One after the other, so that an older state never comes last.
  void _save() {
    final text = jsonEncode({
      for (final MapEntry(:key, :value) in state.entries)
        if (_holds(value)) key: value.toUtc().toIso8601String(),
    });
    _writing = _writing.then((_) => _phone.write(_key, text));
  }
}
