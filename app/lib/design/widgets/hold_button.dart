import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../texts.dart';
import '../icons.dart';
import '../motion.dart';
import '../tokens.dart';

/// Sends only after a hold of 1.5 seconds. The ring shows how much is missing,
/// so it also moves with less motion.
class EdrakHoldButton extends StatefulWidget {
  const EdrakHoldButton({required this.onHeld, this.held = 0, super.key});

  final VoidCallback onHeld;

  /// Where the ring starts, from 0 to 1. Only for the gallery.
  final double held;

  @override
  State<EdrakHoldButton> createState() => _EdrakHoldButtonState();
}

class _EdrakHoldButtonState extends State<EdrakHoldButton>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    value: widget.held,
    duration: EdrakMotions.holdRing.duration,
    reverseDuration: EdrakMotions.holdRingBack,
  )..addStatusListener(_onStatus);

  void _onStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    HapticFeedback.mediumImpact();
    _controller.value = 0;
    widget.onHeld();
  }

  void _down() => _controller.forward(from: 0);

  /// A finger that slides away from the button has changed its mind.
  void _move(PointerMoveEvent event) {
    const middle = Offset(EdrakTouch.minTarget / 2, EdrakTouch.minTarget / 2);
    if ((event.localPosition - middle).distance > EdrakTouch.minTarget) _up();
  }

  void _up() {
    if (_controller.status == AnimationStatus.forward) _controller.reverse();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    button: true,
    label: Texts.holdToSend,
    // A screen reader has its own long press, which is already on purpose.
    onLongPress: widget.onHeld,
    child: Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (_) => _down(),
      onPointerMove: _move,
      onPointerUp: (_) => _up(),
      onPointerCancel: (_) => _up(),
      child: SizedBox.square(
        dimension: EdrakTouch.minTarget,
        child: CustomPaint(
          foregroundPainter: _HoldRing(_controller),
          child: const DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: EdrakColours.accent,
            ),
            child: Padding(
              padding: EdgeInsets.only(left: 2),
              child: Center(
                child: EdrakIcon(
                  EdrakIcons.send,
                  size: 20,
                  color: EdrakColours.accentInk,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _HoldRing extends CustomPainter {
  _HoldRing(this.held) : super(repaint: held);

  final Animation<double> held;

  @override
  void paint(Canvas canvas, Size size) {
    final box = Rect.fromCircle(center: size.center(Offset.zero), radius: 27);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    canvas.drawOval(box, paint..color = EdrakColours.holdTrack);
    if (held.value == 0) return;
    canvas.drawArc(
      box,
      -math.pi / 2,
      2 * math.pi * held.value,
      false,
      paint..color = EdrakColours.holdRing,
    );
  }

  @override
  bool shouldRepaint(_HoldRing old) => old.held != held;
}
