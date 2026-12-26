import 'package:flutter/widgets.dart';

import '../motion.dart';

/// Comes in once: it grows, fades and moves a little. With less motion it only
/// fades.
class EdrakEnter extends StatefulWidget {
  const EdrakEnter({
    required this.motion,
    required this.child,
    this.from = 14,
    this.play = true,
    super.key,
  });

  final EdrakMotion motion;

  /// Where it starts, below its place. Negative is above.
  final double from;

  /// False: it is simply there. Only read at the first build.
  final bool play;
  final Widget child;

  @override
  State<EdrakEnter> createState() => _EdrakEnterState();
}

class _EdrakEnterState extends State<EdrakEnter>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this);
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (!widget.play) {
      _controller.value = 1;
      return;
    }
    _controller
      ..duration = widget.motion.of(context).duration
      ..forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final less = reduceMotionOf(context);
    final curve = widget.motion.of(context).curve;
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        // The same widgets from start to end: with others, the parts inside
        // would lose their state when the movement is over.
        final value = _controller.isCompleted
            ? 1.0
            : curve.transform(_controller.value);
        return Align(
          heightFactor: less ? 1 : value.clamp(0, 1),
          alignment: Alignment.topCenter,
          child: Transform.translate(
            offset: Offset(0, less ? 0 : widget.from * (1 - value)),
            child: Opacity(opacity: value.clamp(0, 1), child: child),
          ),
        );
      },
    );
  }
}
