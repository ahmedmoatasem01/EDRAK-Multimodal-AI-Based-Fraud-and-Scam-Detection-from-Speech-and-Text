import 'package:flutter/widgets.dart';

import '../motion.dart';
import '../tokens.dart';

/// Three dots that hop one after the other. With less motion they stand still.
class EdrakTypingDots extends StatefulWidget {
  const EdrakTypingDots({this.colour = EdrakColours.typing, super.key});

  final Color colour;

  @override
  State<EdrakTypingDots> createState() => _EdrakTypingDotsState();
}

class _EdrakTypingDotsState extends State<EdrakTypingDots>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: EdrakMotions.typingDots.duration,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotionOf(context)) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Up in the first 30 %, down until 60 %, then a rest. Each dot starts an eighth later than the one before.
  double _height(int dot) {
    final time = (_controller.value - dot / 8) % 1;
    final way = switch (time) {
      < .3 => time / .3,
      < .6 => (.6 - time) / .3,
      _ => 0.0,
    };
    return EdrakMotions.typingDots.curve.transform(way);
  }

  @override
  Widget build(BuildContext context) {
    final still = reduceMotionOf(context);
    return ExcludeSemantics(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var dot = 0; dot < 3; dot++) ...[
              if (dot > 0) const SizedBox(width: 3),
              Transform.translate(
                offset: Offset(0, still ? 0 : -3 * _height(dot)),
                child: Container(
                  width: 4,
                  height: 4,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: widget.colour.withValues(
                      alpha: still ? 1 : .35 + .65 * _height(dot),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
