import 'dart:async';

import 'package:flutter/widgets.dart';

import '../motion.dart';

/// A ring that opens around a round part twice, and then stands still. With
/// less motion it does not show.
class EdrakRing extends StatefulWidget {
  const EdrakRing({
    required this.colour,
    required this.child,
    this.spread = 14,
    this.active = true,
    this.wait,
    super.key,
  });

  final Color colour;
  final double spread;

  /// It opens when this becomes true.
  final bool active;

  /// How long it waits. Without a value: until a card has come in.
  final Duration? wait;
  final Widget child;

  @override
  State<EdrakRing> createState() => _EdrakRingState();
}

class _EdrakRingState extends State<EdrakRing>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: EdrakMotions.warningRing.duration,
  );
  Timer? _wait;

  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _start();
  }

  @override
  void didUpdateWidget(EdrakRing old) {
    super.didUpdateWidget(old);
    if (widget.active) {
      _start();
    } else {
      _wait?.cancel();
      _controller.reset();
      _started = false;
    }
  }

  void _start() {
    if (_started || !widget.active || reduceMotionOf(context)) return;
    _started = true;
    _wait = Timer(widget.wait ?? EdrakMotions.cardIn.duration, () {
      unawaited(_controller.repeat(count: EdrakMotions.warningRingTimes));
    });
  }

  @override
  void dispose() {
    _wait?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    child: widget.child,
    builder: (context, child) {
      final value = EdrakMotions.warningRing.curve.transform(_controller.value);
      return DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          boxShadow: [
            if (_controller.isAnimating)
              BoxShadow(
                color: widget.colour.withValues(
                  alpha: widget.colour.a * (1 - value),
                ),
                spreadRadius: widget.spread * value,
              ),
          ],
        ),
        child: child,
      );
    },
  );
}
