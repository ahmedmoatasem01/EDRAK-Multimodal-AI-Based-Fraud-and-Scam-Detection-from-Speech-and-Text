import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../texts.dart';
import '../icons.dart';
import '../tokens.dart';
import '../typography.dart';

/// The first letters of the first two words. Empty when there is no name.
String initialsOf(String name) {
  if (name == Texts.noName) return '?';
  final letters = name
      .trim()
      .split(RegExp(r'\s+'))
      // "Nour (sister)" is NS.
      .map((word) => word.replaceFirst(RegExp(r'^\p{P}+', unicode: true), ''))
      .where((word) => word.isNotEmpty)
      .take(2)
      .map((word) => word.characters.first.toUpperCase());
  // Two Arabic letters would join and could look like a word. The invisible
  // sign between them keeps them apart.
  final arabic = letters.any(RegExp('[\u0600-\u06FF]').hasMatch);
  return letters.join(arabic ? '\u200C' : '');
}

class EdrakAvatar extends StatelessWidget {
  const EdrakAvatar(
    this.name, {
    this.size = 48,
    this.saved = true,
    this.tone = 0,
    this.me = false,
    this.warned = false,
    this.call = false,
    this.callWarned = false,
    super.key,
  });

  final String name;
  final double size;

  /// A dashed edge means that the person is not saved (rule R10).
  final bool saved;

  /// One of five greys. The same person always gets the same one.
  final int tone;
  final bool me;

  /// The orange mark at the corner.
  final bool warned;

  /// Larger letters and a brighter ink, for the call screen.
  final bool call;

  /// The colours during a warning in a call.
  final bool callWarned;

  static const _tones = [
    EdrakColours.av1,
    EdrakColours.av2,
    EdrakColours.av3,
    EdrakColours.av4,
    EdrakColours.av5,
  ];

  @override
  Widget build(BuildContext context) {
    final (ground, ink) = switch (this) {
      _ when me => (EdrakColours.meBg, EdrakColours.meInk),
      _ when callWarned => (EdrakColours.cwAv, EdrakColours.cwAvInk),
      _ when call => (EdrakColours.callAv, EdrakColours.callAvInk),
      _ when !saved => (EdrakColours.avUnknown, EdrakColours.avUnknownInk),
      _ => (_tones[tone % _tones.length], EdrakColours.avInk),
    };
    // From the pictures: 14 at 40, 16 at 48, 32 at 104, 34 at 112.
    final letters = call || callWarned
        ? size * .304
        : (size < 48 ? size * .35 : size / 3);
    final circle = CustomPaint(
      foregroundPainter: me
          ? null
          : _Edge(
              dashed: !saved,
              colour: callWarned
                  ? EdrakColours.cwEdge
                  : EdrakColours.avUnknownEdge,
            ),
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(shape: BoxShape.circle, color: ground),
        child: Text(
          initialsOf(name),
          // The circle does not grow, so its letters must not either.
          textScaler: TextScaler.noScaling,
          style: EdrakType.body600.copyWith(
            fontSize: me ? 15 : letters,
            height: 1,
            color: ink,
          ),
        ),
      ),
    );
    return ExcludeSemantics(
      excluding: !warned,
      child: warned
          ? Stack(
              clipBehavior: Clip.none,
              children: [
                ExcludeSemantics(child: circle),
                const Positioned(right: -4, bottom: -4, child: _Mark()),
              ],
            )
          : circle,
    );
  }
}

class _Mark extends StatelessWidget {
  const _Mark();

  @override
  Widget build(BuildContext context) => Container(
    width: 20,
    height: 20,
    alignment: Alignment.center,
    decoration: const BoxDecoration(
      shape: BoxShape.circle,
      color: EdrakColours.warn,
      boxShadow: [BoxShadow(color: EdrakColours.ground, spreadRadius: 3)],
    ),
    child: const EdrakIcon(
      EdrakIcons.mark,
      size: 12,
      color: EdrakColours.warnInk,
      label: Texts.warning,
    ),
  );
}

class _Edge extends CustomPainter {
  const _Edge({required this.dashed, required this.colour});

  final bool dashed;
  final Color colour;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..style = PaintingStyle.stroke;
    if (!dashed) {
      paint
        ..strokeWidth = 1
        ..color = EdrakColours.avLine;
      canvas.drawCircle(size.center(Offset.zero), size.width / 2 - .5, paint);
      return;
    }
    paint
      ..strokeWidth = EdrakColours.avUnknownEdgeWidth
      ..color = colour;
    final radius = (size.width - paint.strokeWidth) / 2;
    // Dashes and gaps of about 3, a whole number of them around the circle.
    final count = (2 * math.pi * radius / 6).round();
    final step = 2 * math.pi / count;
    final box = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: radius,
    );
    for (var i = 0; i < count; i++) {
      canvas.drawArc(box, i * step, step / 2, false, paint);
    }
  }

  @override
  bool shouldRepaint(_Edge old) => old.dashed != dashed || old.colour != colour;
}
