import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../motion.dart';

/// Repeats [builder] with a value from 0 to 1. With less motion it stands still
/// at [still].
class EdrakRepeat extends StatefulWidget {
  const EdrakRepeat({
    required this.duration,
    required this.builder,
    this.still = 0,
    super.key,
  });

  final Duration duration;
  final Widget Function(BuildContext context, double value) builder;
  final double still;

  @override
  State<EdrakRepeat> createState() => _EdrakRepeatState();
}

class _EdrakRepeatState extends State<EdrakRepeat>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
  );
  bool _less = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _less = reduceMotionOf(context);
    if (_less) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      unawaited(_controller.repeat());
    }
  }

  @override
  void didUpdateWidget(EdrakRepeat old) {
    super.didUpdateWidget(old);
    if (old.duration == widget.duration) return;
    _controller.duration = widget.duration;
    if (!_less) unawaited(_controller.repeat());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    builder: (context, _) =>
        widget.builder(context, _less ? widget.still : _controller.value),
  );
}

/// There and back again with the calm curve of the design: 0, 1, 0.
/// [delay] is a part of the whole round.
double edrakWave(double value, [double delay = 0]) {
  final t = (value - delay) % 1;
  return Curves.easeInOut.transform(1 - (2 * t - 1).abs());
}

/// Three small bars that move while a call is checked.
class EdrakListeningBars extends StatelessWidget {
  const EdrakListeningBars({required this.color, super.key});

  final Color color;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: EdrakRepeat(
      duration: EdrakMotions.callListeningBars.duration,
      builder: (context, value) => CustomPaint(
        size: const Size(10, 12),
        painter: _Bars(color, reduceMotionOf(context) ? null : value),
      ),
    ),
  );
}

class _Bars extends CustomPainter {
  const _Bars(this.color, this.value);

  final Color color;

  /// Null: all bars stand still at their full height.
  final double? value;

  // 0, 0.25 and 0.5 seconds of the 1.1 seconds of one round.
  static const _delays = [0.0, .25 / 1.1, .5 / 1.1];

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    for (final (i, delay) in _delays.indexed) {
      final value = this.value;
      final part = value == null ? 1.0 : .3 + .7 * edrakWave(value, delay);
      final height = math.max(size.height * part, 2.0);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(i * 4, (size.height - height) / 2, 2, height),
          const Radius.circular(1),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_Bars old) => old.value != value || old.color != color;
}
