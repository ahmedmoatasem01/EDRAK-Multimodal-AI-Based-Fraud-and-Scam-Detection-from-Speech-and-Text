import 'package:edrak/platform/warning_signal.dart';

/// Remembers what the phone should do.
class TestSignal implements WarningSignal {
  final given = <String>[];

  @override
  Future<void> give({required bool sound, required bool vibrate}) async =>
      given.add([if (sound) 'sound', if (vibrate) 'vibrate'].join(' '));
}
