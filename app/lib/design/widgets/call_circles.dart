import 'dart:async';
import 'dart:ui';

import 'package:flutter/widgets.dart';

import '../motion.dart';
import '../tokens.dart';
import 'avatar.dart';
import 'listening_bars.dart';

/// The picture of the other person with the light around it: calm and white, or
/// glowing like embers after a warning. The circles reach far over its own box
/// and lie behind everything that comes after it.
class EdrakCallCircles extends StatefulWidget {
  const EdrakCallCircles(
    this.name, {
    required this.saved,
    required this.warned,
    super.key,
  });

  final String name;
  final bool saved;
  final bool warned;

  @override
  State<EdrakCallCircles> createState() => _EdrakCallCirclesState();
}

class _EdrakCallCirclesState extends State<EdrakCallCircles>
    with SingleTickerProviderStateMixin {
  late final _ripple = AnimationController(
    vsync: this,
    duration: EdrakMotions.callRipple.duration,
  );

  @override
  void didUpdateWidget(EdrakCallCircles old) {
    super.didUpdateWidget(old);
    if (widget.warned && !old.warned && !reduceMotionOf(context)) {
      unawaited(_ripple.forward(from: 0));
    }
  }

  @override
  void dispose() {
    _ripple.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final change = EdrakMotions.callToWarning.of(context);
    final breathe = widget.warned
        ? EdrakMotions.callBreatheWarning
        : EdrakMotions.callBreatheCalm;
    return TweenAnimationBuilder<double>(
      tween: Tween(end: widget.warned ? 1 : 0),
      duration: change.duration,
      curve: change.curve,
      builder: (context, warmth, _) => SizedBox.square(
        dimension: lerpDouble(240, 220, warmth),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Positioned.fill(
              child: RepaintBoundary(
                child: EdrakRepeat(
                  duration: breathe.duration,
                  builder: (context, value) => CustomPaint(
                    painter: _Circles(
                      warmth: warmth,
                      breath: reduceMotionOf(context) ? null : value,
                      ripple: _ripple,
                    ),
                  ),
                ),
              ),
            ),
            EdrakAvatar(
              widget.name,
              size: lerpDouble(112, 104, warmth)!,
              saved: widget.saved,
              call: true,
              callWarned: widget.warned,
            ),
          ],
        ),
      ),
    );
  }
}

class _Circles extends CustomPainter {
  _Circles({required this.warmth, required this.breath, required this.ripple})
    : super(repaint: ripple);

  /// 0 is calm, 1 is after a warning.
  final double warmth;

  /// Where the breath is, from 0 to 1. Null: all circles stand still.
  final double? breath;
  final Animation<double> ripple;

  static const _glow = 560.0;

  /// Width, calm, warned, and when its breath starts. The outer three stand
  /// still.
  static const _discs = <(double, Color, Color, double?)>[
    (840, EdrakColours.d6, EdrakColours.cwD6, null),
    (600, EdrakColours.d5, EdrakColours.cwD5, null),
    (420, EdrakColours.d4, EdrakColours.cwD4, null),
    (288, EdrakColours.d3, EdrakColours.cwD3, .7 / 2.6),
    (200, EdrakColours.d2, EdrakColours.cwD2, .35 / 2.6),
    (136, EdrakColours.d1, EdrakColours.cwD1, 0),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero);
    _light(canvas, centre, EdrakGlows.calm, 1 - warmth);
    _light(canvas, centre, EdrakGlows.warning, warmth);

    final line = Paint()
      ..style = PaintingStyle.stroke
      ..color = Color.lerp(
        EdrakColours.discLine,
        EdrakColours.cwDiscLine,
        warmth,
      )!;
    final breath = this.breath;
    for (final (width, calm, warned, delay) in _discs) {
      final grow = delay == null || breath == null
          ? 1.0
          : 1 + (EdrakMotions.breatheScale - 1) * edrakWave(breath, delay);
      final radius = width / 2 * grow;
      line.strokeWidth = grow;
      canvas
        ..drawCircle(
          centre,
          radius,
          Paint()..color = Color.lerp(calm, warned, warmth)!,
        )
        ..drawCircle(centre, radius - grow / 2, line);
    }

    if (!ripple.isAnimating) return;
    final part = EdrakMotions.callRipple.curve.transform(ripple.value);
    final scale = 1 + 2.4 * part;
    const colour = EdrakColours.ripple;
    canvas.drawCircle(
      centre,
      51 * scale,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2 * scale
        ..color = colour.withValues(alpha: colour.a * .9 * (1 - part)),
    );
  }

  void _light(Canvas canvas, Offset centre, RadialGradient light, double part) {
    if (part == 0) return;
    final box = Rect.fromCircle(center: centre, radius: _glow / 2);
    final paint = Paint()..shader = light.scale(part).createShader(box);
    canvas.drawCircle(centre, _glow / 2, paint);
  }

  @override
  bool shouldRepaint(_Circles old) =>
      old.warmth != warmth || old.breath != breath;
}
