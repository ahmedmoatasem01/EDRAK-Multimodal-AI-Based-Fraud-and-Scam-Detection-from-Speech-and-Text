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
import 'voice_bubble.dart';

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
    this.onTestPayment,
    super.key,
  });

  final EdrakMessageController controller;
  final int? maxLength;
  final VoidCallback onSend;

  /// Null while a call is running (rule R4).
  final VoidCallback? onRecord;
  final bool holdToSend;
  final FocusNode? focusNode;

  /// The plus. Files are not part of version 1, so it only shows in the pilot.
  final VoidCallback? onTestPayment;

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
          if (onTestPayment != null) ...[
            _Round(
              EdrakIcons.plus,
              label: Texts.testPayment,
              onTap: onTestPayment,
              soft: true,
            ),
            const SizedBox(width: EdrakSpace.s8),
          ],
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

/// The same line while a voice note is recorded, and after it until it is sent. No approved picture shows it: it uses the
/// parts of [EdrakChatBox] and of the voice bubble.
class EdrakRecordBox extends StatelessWidget {
  const EdrakRecordBox({
    required this.recording,
    required this.bars,
    required this.time,
    required this.onCancel,
    required this.onStop,
    required this.onPlay,
    required this.onSend,
    this.playing = false,
    this.played = 0,
    super.key,
  });

  final bool recording;
  final List<double> bars;
  final String time;
  final bool playing;
  final double played;
  final VoidCallback onCancel;
  final VoidCallback onStop;

  /// Null while a call is running (rule R4).
  final VoidCallback? onPlay;

  /// Null while it is too short.
  final VoidCallback? onSend;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      EdrakPress(
        onTap: onCancel,
        label: Texts.cancel,
        child: const EdrakIcon(
          EdrakIcons.close,
          size: 20,
          color: EdrakColours.ink2,
        ),
      ),
      const SizedBox(width: 4),
      Expanded(
        child: Container(
          height: EdrakTouch.minTarget,
          padding: const EdgeInsets.only(right: EdrakSpace.s14),
          decoration: BoxDecoration(
            color: EdrakColours.field,
            border: Border.all(color: EdrakColours.fieldLine),
            borderRadius: BorderRadius.circular(EdrakRadius.tile),
          ),
          child: Row(
            children: [
              EdrakPress(
                onTap: recording ? onStop : onPlay,
                label: recording
                    ? Texts.stop
                    : playing
                    ? Texts.pauseVoiceNote
                    : Texts.playVoiceNote,
                child: EdrakIcon(
                  recording
                      ? EdrakIcons.stop
                      : playing
                      ? EdrakIcons.pause
                      : EdrakIcons.play,
                  size: 18,
                  color: !recording && onPlay == null
                      ? EdrakColours.ink3
                      : EdrakColours.ink,
                ),
              ),
              Expanded(
                child: Semantics(
                  container: true,
                  liveRegion: true,
                  label: recording
                      ? Texts.recording
                      : Texts.voiceNote(marked: false),
                  child: ClipRect(
                    child: EdrakNoteBars(
                      bars,
                      moves: recording || playing,
                      played: played,
                      rest: recording ? EdrakColours.end : EdrakColours.vnBar,
                      done: EdrakColours.ink,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: EdrakSpace.s10),
              Text(
                time,
                style: EdrakType.note500.copyWith(
                  color: EdrakColours.ink2,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(width: EdrakSpace.s8),
      _Round(EdrakIcons.send, label: Texts.send, onTap: onSend),
    ],
  );
}

class _Round extends StatelessWidget {
  const _Round(
    this.icon, {
    required this.label,
    required this.onTap,
    this.soft = false,
  });

  final EdrakIcons icon;
  final String label;
  final VoidCallback? onTap;

  /// Grey: not what most people are here for.
  final bool soft;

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
        color: soft || onTap == null
            ? EdrakColours.btnSoft
            : EdrakColours.accent,
      ),
      child: EdrakIcon(
        icon,
        size: soft ? 22 : 20,
        color: onTap == null
            ? EdrakColours.ink3
            : soft
            ? EdrakColours.inkHi
            : EdrakColours.accentInk,
      ),
    ),
  );
}
