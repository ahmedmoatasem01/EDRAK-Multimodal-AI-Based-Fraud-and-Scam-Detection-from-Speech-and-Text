import 'dart:async';

import 'package:flutter/widgets.dart';

import '../motion.dart';

/// Buttons that come up where other buttons were. They take a tap only after a moment, so that the second tap of a
/// nervous double tap does not press what nobody has seen yet. A new [key] starts it again.
class EdrakSettle extends StatefulWidget {
  const EdrakSettle({required this.child, required super.key});

  final Widget child;

  @override
  State<EdrakSettle> createState() => _EdrakSettleState();
}

class _EdrakSettleState extends State<EdrakSettle> {
  bool _ready = false;
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(EdrakMotions.settle, () => setState(() => _ready = true));
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      AbsorbPointer(absorbing: !_ready, child: widget.child);
}
