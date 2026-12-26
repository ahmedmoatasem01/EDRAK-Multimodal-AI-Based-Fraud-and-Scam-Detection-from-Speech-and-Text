import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../../texts.dart';
import '../icons.dart';
import '../tokens.dart';
import '../typography.dart';
import 'hold_button.dart';
import 'marked_text.dart';
import 'pills.dart';
import 'press.dart';
import 'search_field.dart';

/// The text that is being written. It shows [marks], such as a code, in orange.
class EdrakMessageController extends TextEditingController {
  EdrakMessageController({super.text});

  List<TextRange> _marks = const [];
  List<TextRange> get marks => _marks;
  set marks(List<TextRange> value) {
    if (listEquals(value, _marks)) return;
    _marks = value;
    notifyListeners();
  }

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    required bool withComposing,
    TextStyle? style,
  }) => _marks.isEmpty
      ? super.buildTextSpan(
          context: context,
          style: style,
          withComposing: withComposing,
        )
      : markedSpan(
          text,
          _marks,
          style: style ?? EdrakType.body400,
          mark: const TextStyle(
            color: EdrakColours.markInk,
            letterSpacing: .08 * 16,
            fontFeatures: [FontFeature.tabularFigures()],
            decoration: TextDecoration.underline,
            decorationColor: EdrakColours.markLine,
            // 2 on the screen, as below the marked words of a bubble.
            decorationThickness: 2.7,
          ),
        );
}

/// The line at the bottom of a chat. Empty it records, with text it sends, and
/// while the text looks like a code it only sends after a hold.
class EdrakChatBox extends StatelessWidget {
  const EdrakChatBox({
    required this.controller,
    required this.onSend,
    required this.onRecord,
    this.holdToSend = false,
    this.focusNode,
    this.maxLength,
    super.key,
  });

  final EdrakMessageController controller;
  final int? maxLength;
  final VoidCallback onSend;

  /// Null while a call is running (rule R4).
  final VoidCallback? onRecord;
  final bool holdToSend;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      if (holdToSend) ...[
        const EdrakCodeHint(),
        const SizedBox(height: EdrakSpace.s10),
      ],
      Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: EdrakFieldBox(
              child: EdrakTextInput(
                hint: Texts.message,
                style: EdrakType.body400,
                controller: controller,
                focusNode: focusNode,
                maxLines: 5,
                maxLength: maxLength,
              ),
            ),
          ),
          const SizedBox(width: EdrakSpace.s8),
          ListenableBuilder(
            listenable: controller,
            builder: (context, _) => switch (controller.text.trim()) {
              '' => _Round(
                EdrakIcons.microphone,
                label: Texts.recordVoiceNote,
                onTap: onRecord,
              ),
              _ when holdToSend => EdrakHoldButton(onHeld: onSend),
              _ => _Round(EdrakIcons.send, label: Texts.send, onTap: onSend),
            },
          ),
        ],
      ),
    ],
  );
}

class _Round extends StatelessWidget {
  const _Round(this.icon, {required this.label, required this.onTap});

  final EdrakIcons icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => EdrakPress(
    onTap: onTap,
    label: label,
    child: Container(
      width: EdrakTouch.minTarget,
      height: EdrakTouch.minTarget,
      padding: EdgeInsets.only(left: icon == EdrakIcons.send ? 2 : 0),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: onTap == null ? EdrakColours.btnSoft : EdrakColours.accent,
      ),
      child: EdrakIcon(
        icon,
        size: 20,
        color: onTap == null ? EdrakColours.ink3 : EdrakColours.accentInk,
      ),
    ),
  );
}
