import 'package:flutter/widgets.dart';

import '../motion.dart';
import '../tokens.dart';

/// Everything that can be tapped: it gets smaller while pressed, takes a tap in
/// at least 48 x 48, works with a keyboard, and is read aloud as a button.
class EdrakPress extends StatefulWidget {
  const EdrakPress({
    required this.onTap,
    required this.child,
    this.label,
    this.selected,
    this.toggled,
    this.radius = EdrakRadius.pill,
    this.scale = EdrakMotions.pressScale,
    this.pressedGround,
    this.partsSpeak = false,
    super.key,
  });

  /// Null means that it cannot be used now.
  final VoidCallback? onTap;
  final Widget child;

  /// Read aloud instead of the texts inside. Needed when there is only an icon.
  final String? label;
  final bool? selected;
  final bool? toggled;

  /// The corners of the ring that shows the keyboard focus.
  final double radius;
  final double scale;

  /// A row of a list gets this colour behind it while pressed.
  final Color? pressedGround;

  /// The parts inside are buttons of their own for a screen reader.
  final bool partsSpeak;

  @override
  State<EdrakPress> createState() => _EdrakPressState();
}

class _EdrakPressState extends State<EdrakPress> {
  bool _pressed = false;
  bool _focused = false;

  void _press(bool value) {
    if (_pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final onTap = widget.onTap;
    final small = _pressed && !reduceMotionOf(context);
    final motion = EdrakMotions.press.of(context);
    final press = _touch(onTap, small: small, motion: motion);
    if (widget.partsSpeak) return press;
    return Semantics(
      container: true,
      button: true,
      enabled: onTap != null,
      label: widget.label,
      selected: widget.selected,
      toggled: widget.toggled,
      excludeSemantics: widget.label != null,
      onTap: onTap,
      child: press,
    );
  }

  Widget _touch(
    VoidCallback? onTap, {
    required bool small,
    required EdrakMotion motion,
  }) => FocusableActionDetector(
    enabled: onTap != null,
    includeFocusSemantics: !widget.partsSpeak,
    mouseCursor: SystemMouseCursors.click,
    onShowFocusHighlight: (value) => setState(() => _focused = value),
    actions: {
      ActivateIntent: CallbackAction<ActivateIntent>(
        onInvoke: (_) => onTap?.call(),
      ),
    },
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTap: onTap,
      onTapDown: onTap == null ? null : (_) => _press(true),
      onTapUp: (_) => _press(false),
      onTapCancel: () => _press(false),
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minWidth: EdrakTouch.minTarget,
          minHeight: EdrakTouch.minTarget,
        ),
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: AnimatedScale(
            scale: small ? widget.scale : 1,
            duration: motion.duration,
            curve: motion.curve,
            child: CustomPaint(
              painter: _pressed && widget.pressedGround != null
                  ? _Ground(widget.pressedGround!)
                  : null,
              foregroundPainter: _focused ? _Focus(widget.radius) : null,
              child: widget.child,
            ),
          ),
        ),
      ),
    ),
  );
}

class _Ground extends CustomPainter {
  const _Ground(this.colour);

  final Color colour;

  @override
  void paint(Canvas canvas, Size size) =>
      canvas.drawRect(Offset.zero & size, Paint()..color = colour);

  @override
  bool shouldRepaint(_Ground old) => old.colour != colour;
}

/// A line of 2 around the part, 2 away from it.
class _Focus extends CustomPainter {
  const _Focus(this.radius);

  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final box = (Offset.zero & size).inflate(3);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        box,
        Radius.circular(radius.clamp(0, box.shortestSide / 2)),
      ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = EdrakColours.focus,
    );
  }

  @override
  bool shouldRepaint(_Focus old) => old.radius != radius;
}
