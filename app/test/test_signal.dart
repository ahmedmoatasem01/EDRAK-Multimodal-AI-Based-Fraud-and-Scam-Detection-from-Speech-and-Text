import 'package:edrak/platform/warning_signal.dart';

/// Remembers what the phone should do.
class TestSignal implements WarningSignal {
  final given = <String>[];

  @override
  Future<void> give({required bool sound, required bool vibrate}) async =>
      given.add([if (sound) 'sound', if (vibrate) 'vibrate'].join(' '));

  @override
  Future<void> giveInCall(
    String callId, {
    required String title,
    required String line,
    required bool sound,
    required bool vibrate,
    required bool fill,
  }) async => given.add(
    [
      '$callId: $title / $line',
      if (sound) 'tone',
      if (vibrate) 'vibrate',
      if (fill) 'fill',
    ].join(' '),
  );
}
