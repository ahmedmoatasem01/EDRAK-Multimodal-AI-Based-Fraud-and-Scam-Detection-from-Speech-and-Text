import 'package:flutter/widgets.dart';

import 'package:edrak/data/models/parts.dart';
import 'package:edrak/data/models/values.dart';
import 'package:edrak/design/icons.dart';
import 'package:edrak/design/motion.dart';
import 'package:edrak/design/tokens.dart';
import 'package:edrak/design/typography.dart';
import 'package:edrak/texts.dart';

enum Protection { on, some, off }

/// Rule R10. "Basic checks" are not a real model, so they never count as on.
Protection protectionOf(Parts parts) {
  final real = [
    parts.chats,
    parts.voiceNotes,
    parts.calls,
  ].where((part) => part == PartState.on).length;
  return switch (real) {
    3 => Protection.on,
    0 => Protection.off,
    _ => Protection.some,
  };
}

String _stateText(PartState state) => switch (state) {
  PartState.on => Texts.on,
  PartState.basic => Texts.basicChecks,
  PartState.off => Texts.notChecked,
};

/// The white card of Shield. The approved picture shows it with everything on. When something is not, the tick becomes
/// the mark, and every part says how it is checked.
class ProtectionCard extends StatelessWidget {
  const ProtectionCard(this.parts, {super.key});

  final Parts parts;

  @override
  Widget build(BuildContext context) {
    final protection = protectionOf(parts);
    final on = protection == Protection.on;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: EdrakColours.hero,
        border: Border.all(color: EdrakColours.heroLine),
        borderRadius: BorderRadius.circular(28),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Orb(on: on),
          const SizedBox(height: EdrakSpace.s16),
          Semantics(
            header: true,
            liveRegion: true,
            child: Text(
              switch (protection) {
                Protection.on => Texts.protectionOn,
                Protection.some => Texts.someChecksOff,
                Protection.off => Texts.protectionOff,
              },
              style: EdrakType.titleSection600.copyWith(
                color: EdrakColours.heroInk,
              ),
            ),
          ),
          const SizedBox(height: EdrakSpace.s14),
          Wrap(
            spacing: EdrakSpace.s8,
            runSpacing: EdrakSpace.s8,
            children: [
              for (final (name, icon, state) in [
                (Texts.chats, EdrakIcons.chat, parts.chats),
                (Texts.voiceNotes, EdrakIcons.microphone, parts.voiceNotes),
                (Texts.calls, EdrakIcons.phone, parts.calls),
              ])
                _Part(name, icon, _stateText(state), showState: !on),
            ],
          ),
        ],
      ),
    );
  }
}

class _Part extends StatelessWidget {
  const _Part(this.name, this.icon, this.state, {required this.showState});

  final String name;
  final EdrakIcons icon;
  final String state;
  final bool showState;

  @override
  Widget build(BuildContext context) {
    final style = EdrakType.label400.copyWith(color: EdrakColours.heroChipInk);
    return Semantics(
      label: '$name: $state',
      excludeSemantics: true,
      child: Container(
        constraints: const BoxConstraints(minHeight: 32),
        padding: const EdgeInsets.fromLTRB(10, 6, 12, 6),
        decoration: BoxDecoration(
          color: EdrakColours.heroChip,
          borderRadius: BorderRadius.circular(EdrakRadius.pill),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            EdrakIcon(
              icon,
              size: 15,
              stroke: 1.9,
              color: EdrakColours.heroChipIcon,
            ),
            const SizedBox(width: EdrakSpace.s6),
            Flexible(
              child: Text.rich(
                TextSpan(
                  text: name,
                  children: [
                    if (showState)
                      TextSpan(
                        text: '  $state',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                  ],
                ),
                style: style,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The black circle. One ring runs out of it when the page opens, and only while everything is on.
class _Orb extends StatefulWidget {
  const _Orb({required this.on});

  final bool on;

  @override
  State<_Orb> createState() => _OrbState();
}

class _OrbState extends State<_Orb> with SingleTickerProviderStateMixin {
  static const _wait = Duration(milliseconds: 500);
  static const _reach = 22.0;

  late final _controller = AnimationController(vsync: this);
  bool _shown = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final shown = TickerMode.valuesOf(context).enabled;
    if (shown && !_shown && !reduceMotionOf(context)) {
      _controller
        ..duration = _wait + EdrakMotions.shieldOrb.duration
        ..forward(from: 0);
    }
    _shown = shown;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    builder: (context, child) {
      final all = _controller.duration ?? _wait;
      final value = Interval(
        _wait.inMilliseconds / all.inMilliseconds,
        1,
        curve: EdrakMotions.shieldOrb.curve,
      ).transform(_controller.value);
      final pulse = EdrakColours.orbPulse;
      return Container(
        width: 56,
        height: 56,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: EdrakColours.orbBg,
          border: Border.all(color: EdrakColours.orbLine),
          boxShadow: [
            if (widget.on && _controller.isAnimating)
              BoxShadow(
                color: pulse.withValues(alpha: pulse.a * (1 - value)),
                spreadRadius: _reach * value,
              ),
          ],
        ),
        child: child,
      );
    },
    child: widget.on
        ? const EdrakIcon(
            EdrakIcons.tick,
            size: 28,
            stroke: 2.6,
            color: EdrakColours.orbStem,
          )
        : const EdrakIcon(
            EdrakIcons.mark,
            size: 28,
            color: EdrakColours.orbStem,
          ),
  );
}
