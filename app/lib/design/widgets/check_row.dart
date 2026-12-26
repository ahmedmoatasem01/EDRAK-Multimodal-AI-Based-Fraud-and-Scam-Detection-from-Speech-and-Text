import 'package:flutter/widgets.dart';

import '../icons.dart';
import '../motion.dart';
import '../tokens.dart';
import '../typography.dart';
import 'press.dart';

/// Something to agree to: a circle that gets a tick. No approved picture shows one: it uses the circle of Help now.
class EdrakCheckRow extends StatelessWidget {
  const EdrakCheckRow(
    this.text, {
    required this.checked,
    required this.onChanged,
    this.maxLines,
    super.key,
  });

  final String text;
  final bool checked;
  final ValueChanged<bool>? onChanged;
  final int? maxLines;

  @override
  Widget build(BuildContext context) {
    final motion = EdrakMotions.fade.of(context);
    return EdrakPress(
      onTap: onChanged == null ? null : () => onChanged!(!checked),
      label: text,
      toggled: checked,
      scale: 1,
      radius: EdrakRadius.snackbar,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: EdrakSpace.s8),
        child: Row(
          children: [
            AnimatedContainer(
              duration: motion.duration,
              curve: motion.curve,
              width: 30,
              height: 30,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: checked ? EdrakColours.accent : EdrakColours.fade0,
                border: Border.all(
                  width: 1.5,
                  color: checked ? EdrakColours.accent : EdrakColours.ink3,
                ),
              ),
              child: checked
                  ? const EdrakIcon(
                      EdrakIcons.tick,
                      size: 17,
                      color: EdrakColours.accentInk,
                    )
                  : null,
            ),
            const SizedBox(width: EdrakSpace.s12),
            Expanded(
              child: Text(
                text,
                maxLines: maxLines,
                overflow: maxLines == null ? null : TextOverflow.ellipsis,
                style: EdrakType.body400,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
