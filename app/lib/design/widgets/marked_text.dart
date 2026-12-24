import 'package:flutter/widgets.dart';

import '../motion.dart';
import '../tokens.dart';

/// Arabic and Hebrew letters read from the right.
TextDirection directionOf(String text) {
  for (final rune in text.runes) {
    if ((rune >= 0x0590 && rune <= 0x08FF) ||
        (rune >= 0xFB1D && rune <= 0xFEFC)) {
      return TextDirection.rtl;
    }
    if ((rune >= 0x41 && rune <= 0x5A) ||
        (rune >= 0x61 && rune <= 0x7A) ||
        (rune >= 0xC0 && rune <= 0x24F)) {
      return TextDirection.ltr;
    }
  }
  return TextDirection.ltr;
}

/// Splits [text] at [marks]. Marks that do not fit the text are left out.
TextSpan markedSpan(
  String text,
  List<TextRange> marks, {
  required TextStyle style,
  TextStyle mark = const TextStyle(color: EdrakColours.markInk),
}) {
  final spans = <TextSpan>[];
  var at = 0;
  for (final range in [...marks]..sort((a, b) => a.start.compareTo(b.start))) {
    if (range.start < at || range.end > text.length || range.isCollapsed) {
      continue;
    }
    spans
      ..add(TextSpan(text: text.substring(at, range.start)))
      ..add(TextSpan(text: range.textInside(text), style: mark));
    at = range.end;
  }
  spans.add(TextSpan(text: text.substring(at)));
  return TextSpan(style: style, children: spans);
}

/// A message with the words that EDRAK marked: orange, with a line that draws
/// itself once.
class EdrakMarkedText extends StatelessWidget {
  const EdrakMarkedText(
    this.text, {
    required this.style,
    this.marks = const [],
    super.key,
  });

  final String text;
  final TextStyle style;
  final List<TextRange> marks;

  @override
  Widget build(BuildContext context) {
    final direction = directionOf(text);
    final span = markedSpan(text, marks, style: style);
    final words = Text.rich(span, textDirection: direction);
    if (marks.isEmpty) return words;
    final scaler = MediaQuery.textScalerOf(context);
    final motion = EdrakMotions.markUnderline;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: reduceMotionOf(context) ? 1 : 0, end: 1),
      duration: motion.duration,
      curve: motion.curve,
      child: words,
      builder: (context, value, child) => CustomPaint(
        foregroundPainter: _Lines(span, marks, direction, scaler, value),
        child: child,
      ),
    );
  }
}

class _Lines extends CustomPainter {
  const _Lines(this.span, this.marks, this.direction, this.scaler, this.part);

  final TextSpan span;
  final List<TextRange> marks;
  final TextDirection direction;
  final TextScaler scaler;
  final double part;

  @override
  void paint(Canvas canvas, Size size) {
    final painter = TextPainter(
      text: span,
      textDirection: direction,
      textScaler: scaler,
    )..layout(minWidth: size.width, maxWidth: size.width);
    final paint = Paint()..color = EdrakColours.markLine;
    for (final mark in marks) {
      final boxes = painter.getBoxesForSelection(
        TextSelection(baseOffset: mark.start, extentOffset: mark.end),
      );
      for (final box in boxes) {
        final width = (box.right - box.left) * part;
        final left = box.direction == TextDirection.ltr
            ? box.left
            : box.right - width;
        canvas.drawRect(Rect.fromLTWH(left, box.bottom - 1, width, 2), paint);
      }
    }
    painter.dispose();
  }

  @override
  bool shouldRepaint(_Lines old) => old.part != part || old.span != span;
}
