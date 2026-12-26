import 'dart:ui';

import 'package:flutter/widgets.dart';

import '../tokens.dart';

/// Dark glass: what is behind it shines through, blurred.
class EdrakGlass extends StatelessWidget {
  const EdrakGlass({
    required this.child,
    this.radius = EdrakRadius.pill,
    this.ground = EdrakColours.glass,
    this.line = EdrakColours.glassLine,
    this.floating = true,
    super.key,
  });

  final Widget child;
  final double radius;
  final Color ground;
  final Color line;

  /// With the shadow and the light along the upper edge.
  final bool floating;

  static const _blur = 18.0;

  /// 150 %, with the weights that browsers use.
  static const _saturate = ColorFilter.matrix([
    1.3935, -.3575, -.036, 0, 0, //
    -.1065, 1.1425, -.036, 0, 0, //
    -.1065, -.3575, 1.464, 0, 0, //
    0, 0, 0, 1, 0,
  ]);

  @override
  Widget build(BuildContext context) {
    final corners = BorderRadius.circular(radius);
    return CustomPaint(
      foregroundPainter: floating ? _Light(radius) : null,
      child: ClipRRect(
        borderRadius: corners,
        child: BackdropFilter(
          filter: ImageFilter.compose(
            outer: _saturate,
            inner: ImageFilter.blur(sigmaX: _blur, sigmaY: _blur),
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: ground,
              border: Border.all(color: line),
              borderRadius: corners,
            ),
            // Inside the line, like a border in the design.
            child: Padding(padding: const EdgeInsets.all(1), child: child),
          ),
        ),
      ),
    );
  }
}

/// The shadow lies only around the glass. Below it, it would make it darker.
class _Light extends CustomPainter {
  const _Light(this.radius);

  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final corner = Radius.circular(radius.clamp(0, size.shortestSide / 2));
    final box = RRect.fromRectAndRadius(Offset.zero & size, corner);
    final shadow = EdrakShadows.glass.box;
    canvas
      ..save()
      ..clipPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect((Offset.zero & size).inflate(200))
          ..addRRect(box),
      )
      ..drawRRect(box.shift(shadow.offset), shadow.toPaint())
      ..restore();
    final inner = box.deflate(1);
    canvas.drawPath(
      Path.combine(
        PathOperation.difference,
        Path()..addRRect(inner),
        Path()..addRRect(inner.shift(const Offset(0, 1))),
      ),
      Paint()..color = EdrakShadows.glassInnerTop,
    );
  }

  @override
  bool shouldRepaint(_Light old) => old.radius != radius;
}
