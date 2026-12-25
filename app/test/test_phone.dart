import 'package:edrak/platform/phone_access.dart';

/// A phone with permissions, in the memory of the test.
class TestPhone implements PhoneAccess {
  TestPhone({
    Map<Access, AccessState>? states,
    this.answer = AccessState.on,
    this.madeBy = '',
    this.rings = true,
  }) : states =
           states ??
           {for (final access in Access.values) access: AccessState.ask};

  final Map<Access, AccessState> states;

  /// What the person says to the phone's question.
  AccessState answer;
  final String madeBy;
  final bool rings;

  /// Everything that was asked from the phone.
  final did = <String>[];

  @override
  Future<AccessState?> state(Access access) async => states[access];

  @override
  Future<AccessState?> ask(Access access) async {
    did.add('ask ${access.name}');
    return states[access] = answer;
  }

  @override
  Future<void> openSettings([Access? access]) async =>
      did.add('settings ${access?.name}');

  @override
  Future<String> maker() async => madeBy;

  @override
  Future<bool> ring(Duration time) async {
    did.add('ring ${time.inSeconds}');
    return rings;
  }

  @override
  Future<void> stopRing() async => did.add('stop');
}
