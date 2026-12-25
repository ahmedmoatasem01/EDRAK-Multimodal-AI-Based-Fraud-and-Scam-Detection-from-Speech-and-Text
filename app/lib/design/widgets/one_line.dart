import 'package:flutter/widgets.dart';

import 'marked_text.dart';

/// A name or a message in one line. What does not fit ends in dots, at the end where its language ends.
class EdrakOneLine extends StatelessWidget {
  const EdrakOneLine(
    this.text, {
    required this.style,
    this.textAlign,
    super.key,
  });

  final String text;
  final TextStyle style;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) => Align(
    // A text with dots is cut at the edge of its line, and Arabic letters reach below it. So the line is twice as high
    // as the space it takes.
    widthFactor: 1,
    heightFactor: .5,
    child: Text(
      text,
      textDirection: directionOf(text),
      textAlign: textAlign,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: style.copyWith(height: style.height! * 2),
    ),
  );
}
