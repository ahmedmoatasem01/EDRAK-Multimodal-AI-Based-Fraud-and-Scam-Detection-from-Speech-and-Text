import 'package:flutter/gestures.dart';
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

/// A part of a text that can be tapped.
typedef EdrakLink = ({TextRange range, VoidCallback onTap});

/// Splits [text] at [marks] and at [links]. Marks that do not fit the text are left out.
TextSpan markedSpan(
  String text,
  List<TextRange> marks, {
  required TextStyle style,
  TextStyle mark = const TextStyle(color: EdrakColours.markInk),
  List<(TextRange, GestureRecognizer)> links = const [],
}) {
  bool fits(TextRange range) =>
      range.isValid && !range.isCollapsed && range.end <= text.length;
  final marked = <TextRange>[];
  for (final range in [
    ...marks.where(fits),
  ]..sort((a, b) => a.start.compareTo(b.start))) {
    if (marked.isEmpty || range.start >= marked.last.end) marked.add(range);
  }
  final tapped = links.where((link) => fits(link.$1)).toList();
  final cuts = {
    0,
    text.length,
    for (final range in [...marked, for (final link in tapped) link.$1]) ...[
      range.start,
      range.end,
    ],
  }.toList()..sort();
  return TextSpan(
    style: style,
    children: [
      for (var i = 1; i < cuts.length; i++)
        _piece(text, cuts[i - 1], cuts[i], marked, mark, tapped),
    ],
  );
}

TextSpan _piece(
  String text,
  int start,
  int end,
  List<TextRange> marks,
  TextStyle mark,
  List<(TextRange, GestureRecognizer)> links,
) {
  bool inside(TextRange range) => range.start <= start && end <= range.end;
  final marked = marks.any(inside);
  final link = links.where((link) => inside(link.$1)).firstOrNull;
  return TextSpan(
    text: text.substring(start, end),
    recognizer: link?.$2,
    // A marked link has the line of the mark already.
    style: marked
        ? mark
        : link == null
        ? null
        : const TextStyle(decoration: TextDecoration.underline),
  );
}

/// A message with the words that EDRAK marked: orange, with a line that draws
/// itself once.
class EdrakMarkedText extends StatefulWidget {
  const EdrakMarkedText(
    this.text, {
    required this.style,
    this.marks = const [],
    this.links = const [],
    super.key,
  });

  final String text;
  final TextStyle style;
  final List<TextRange> marks;
  final List<EdrakLink> links;

  @override
  State<EdrakMarkedText> createState() => _EdrakMarkedTextState();
}

class _EdrakMarkedTextState extends State<EdrakMarkedText> {
  /// One for each link, by its place.
  final _taps = <int, TapGestureRecognizer>{};

  @override
  void dispose() {
    for (final tap in _taps.values) {
      tap.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final EdrakMarkedText(:text, :marks, :links, :style) = widget;
    final direction = directionOf(text);
    final span = markedSpan(
      text,
      marks,
      style: style,
      links: [
        for (final (index, link) in links.indexed)
          (
            link.range,
            (_taps[index] ??= TapGestureRecognizer())..onTap = link.onTap,
          ),
      ],
    );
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
