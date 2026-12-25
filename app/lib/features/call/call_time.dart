import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:edrak/data/backend_provider.dart';

/// "01:12", and "1:01:12" after an hour.
String callLength(Duration length) {
  final seconds = length.isNegative ? 0 : length.inSeconds;
  String two(int number) => '$number'.padLeft(2, '0');
  final rest = '${two(seconds ~/ 60 % 60)}:${two(seconds % 60)}';
  return seconds < 3600 ? rest : '${seconds ~/ 3600}:$rest';
}

/// How long a call already runs. Counts by itself.
class CallTime extends ConsumerStatefulWidget {
  const CallTime(this.since, {required this.style, super.key});

  final DateTime since;
  final TextStyle style;

  @override
  ConsumerState<CallTime> createState() => _CallTimeState();
}

class _CallTimeState extends ConsumerState<CallTime> {
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Text(
    callLength(ref.watch(clockProvider)().difference(widget.since)),
    style: widget.style.copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    ),
  );
}
