import 'package:flutter/widgets.dart';

import '../icons.dart';
import '../tokens.dart';
import '../typography.dart';

/// What a list shows when there is nothing in it. No approved picture shows
/// one: it uses the circle and the greys of the lists.
class EdrakEmptyState extends StatelessWidget {
  const EdrakEmptyState(
    this.text, {
    required this.icon,
    this.action,
    super.key,
  });

  final String text;
  final EdrakIcons icon;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(EdrakSpace.screenSide),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 64,
          height: 64,
          alignment: Alignment.center,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: EdrakColours.btnSoft,
          ),
          child: EdrakIcon(icon, size: 28, color: EdrakColours.ink2),
        ),
        const SizedBox(height: EdrakSpace.s16),
        Text(
          text,
          textAlign: TextAlign.center,
          style: EdrakType.body400.copyWith(color: EdrakColours.ink2),
        ),
        if (action != null) ...[
          const SizedBox(height: EdrakSpace.s16),
          action!,
        ],
      ],
    ),
  );
}
