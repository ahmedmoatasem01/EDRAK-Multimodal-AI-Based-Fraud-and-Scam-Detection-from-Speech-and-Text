import 'package:flutter/widgets.dart';

import '../../texts.dart';
import '../icons.dart';
import '../motion.dart';
import '../tokens.dart';
import 'glass.dart';
import 'press.dart';
import 'ring.dart';

/// The buttons at the bottom of a call.
class EdrakCallDock extends StatelessWidget {
  const EdrakCallDock({
    required this.onSpeaker,
    required this.onMute,
    required this.onEnd,
    this.speaker = false,
    this.muted = false,
    this.warned = false,
    super.key,
  });

  final VoidCallback onSpeaker;
  final VoidCallback onMute;
  final VoidCallback onEnd;
  final bool speaker;
  final bool muted;

  /// A ring opens twice around the end button.
  final bool warned;

  @override
  Widget build(BuildContext context) => EdrakGlass(
    radius: 40,
    floating: false,
    ground: warned ? EdrakColours.cwDock : EdrakColours.dock,
    line: warned ? EdrakColours.cwDockLine : EdrakColours.dockLine,
    child: Padding(
      padding: const EdgeInsets.all(EdrakSpace.s10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          _Button(
            EdrakIcons.speaker,
            label: Texts.speaker,
            on: speaker,
            onTap: onSpeaker,
          ),
          _Button(
            muted ? EdrakIcons.microphoneOff : EdrakIcons.microphone,
            label: Texts.mute,
            on: muted,
            onTap: onMute,
          ),
          EdrakEndButton(onTap: onEnd, warned: warned),
        ],
      ),
    ),
  );
}

/// The round red button that ends or declines a call.
class EdrakEndButton extends StatelessWidget {
  const EdrakEndButton({
    required this.onTap,
    this.label = Texts.endCall,
    this.warned = false,
    super.key,
  });

  final VoidCallback onTap;
  final String label;
  final bool warned;

  @override
  Widget build(BuildContext context) => EdrakPress(
    onTap: onTap,
    label: label,
    child: EdrakRing(
      active: warned,
      colour: EdrakColours.cwPulse,
      spread: 16,
      // After the card and its own ring have the first look.
      wait: const Duration(seconds: 1),
      child: const _Round(
        colour: EdrakColours.end,
        child: EdrakIcon(
          EdrakIcons.endCall,
          size: 26,
          color: EdrakColours.cwEndInk,
        ),
      ),
    ),
  );
}

/// The two buttons while somebody calls. No approved picture shows them: they use the parts of [EdrakCallDock].
class EdrakRingDock extends StatelessWidget {
  const EdrakRingDock({
    required this.onDecline,
    required this.onAnswer,
    super.key,
  });

  final VoidCallback onDecline;
  final VoidCallback onAnswer;

  @override
  Widget build(BuildContext context) => EdrakGlass(
    radius: 40,
    floating: false,
    ground: EdrakColours.dock,
    line: EdrakColours.dockLine,
    child: Padding(
      padding: const EdgeInsets.all(EdrakSpace.s10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          EdrakEndButton(onTap: onDecline, label: Texts.decline),
          EdrakPress(
            onTap: onAnswer,
            label: Texts.answer,
            child: const _Round(
              colour: EdrakColours.accent,
              child: EdrakIcon(
                EdrakIcons.phone,
                size: 26,
                color: EdrakColours.accentInk,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _Button extends StatelessWidget {
  const _Button(
    this.icon, {
    required this.label,
    required this.on,
    required this.onTap,
  });

  final EdrakIcons icon;
  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => EdrakPress(
    onTap: onTap,
    label: label,
    toggled: on,
    child: _Round(
      colour: on ? EdrakColours.dockOn : EdrakColours.dockBtn,
      child: EdrakIcon(
        icon,
        size: 24,
        color: on ? EdrakColours.dockOnInk : EdrakColours.ink,
      ),
    ),
  );
}

class _Round extends StatelessWidget {
  const _Round({required this.colour, required this.child});

  final Color colour;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final fade = EdrakMotions.fade.of(context);
    return AnimatedContainer(
      duration: fade.duration,
      curve: fade.curve,
      width: 64,
      height: 64,
      alignment: Alignment.center,
      decoration: BoxDecoration(shape: BoxShape.circle, color: colour),
      child: child,
    );
  }
}
