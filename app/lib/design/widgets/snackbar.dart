import 'package:flutter/widgets.dart';

import '../tokens.dart';
import '../typography.dart';
import 'press.dart';

/// A short message at the bottom, with one thing to do, such as "Undo".
class EdrakSnackbar extends StatelessWidget {
  const EdrakSnackbar(this.text, {this.action, this.onAction, super.key});

  final String text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final action = this.action;
    return Semantics(
      container: true,
      liveRegion: true,
      explicitChildNodes: true,
      child: Container(
        constraints: const BoxConstraints(minHeight: EdrakTouch.minTarget),
        padding: const EdgeInsets.only(left: EdrakSpace.s16, right: 4),
        decoration: BoxDecoration(
          color: EdrakColours.ink,
          borderRadius: BorderRadius.circular(EdrakRadius.snackbar),
        ),
        child: Row(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: EdrakSpace.s8),
                child: Text(
                  text,
                  style: EdrakType.note500.copyWith(color: EdrakColours.ground),
                ),
              ),
            ),
            if (action != null)
              EdrakPress(
                onTap: onAction,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: EdrakSpace.s14,
                  ),
                  child: Text(
                    action,
                    style: EdrakType.note500.copyWith(
                      fontWeight: FontWeight.w600,
                      color: EdrakColours.ground,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
