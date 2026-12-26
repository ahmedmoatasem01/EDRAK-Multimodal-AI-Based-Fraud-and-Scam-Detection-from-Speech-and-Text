import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../texts.dart';
import '../icons.dart';
import '../motion.dart';
import '../tokens.dart';
import '../typography.dart';
import 'filter_chip.dart';
import 'glass.dart';
import 'press.dart';

enum EdrakTab {
  chats(Texts.chats, EdrakIcons.chat),
  calls(Texts.calls, EdrakIcons.phone),
  shield(Texts.shield, EdrakIcons.shield);

  const EdrakTab(this.text, this.icon);

  final String text;
  final EdrakIcons icon;
}

/// The glass capsule with the three pages, and the round button beside it.
class EdrakFooter extends StatelessWidget {
  const EdrakFooter({
    required this.tab,
    required this.onTab,
    required this.onNewChat,
    required this.onNewCall,
    this.newAlert = false,
    super.key,
  });

  final EdrakTab tab;
  final ValueChanged<EdrakTab> onTab;
  final VoidCallback onNewChat;
  final VoidCallback onNewCall;

  /// The orange dot on the shield.
  final bool newAlert;

  @override
  Widget build(BuildContext context) {
    final calls = tab == EdrakTab.calls;
    // The capsule and the round button share one line, so their text stops
    // growing at double size.
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 2,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Flexible(
            // Only a small phone with very large text needs it.
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.bottomLeft,
              child: EdrakGlass(
                child: Padding(
                  padding: const EdgeInsets.all(EdrakSpace.s6),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final item in EdrakTab.values) ...[
                        if (item != EdrakTab.values.first)
                          const SizedBox(width: EdrakSpace.s4),
                        _Tab(
                          item,
                          lit: item == tab,
                          dot: newAlert && item == EdrakTab.shield,
                          onTap: () => onTab(item),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
          EdrakPress(
            onTap: calls ? onNewCall : onNewChat,
            label: calls ? Texts.newCall : Texts.newChat,
            child: EdrakGlass(
              child: SizedBox.square(
                dimension: 58,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    _Turn(EdrakIcons.pencil, shown: !calls),
                    _Turn(EdrakIcons.phone, shown: calls),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab(
    this.tab, {
    required this.lit,
    required this.dot,
    required this.onTap,
  });

  final EdrakTab tab;
  final bool lit;
  final bool dot;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ink = lit ? EdrakColours.tabOnInk : EdrakColours.tabInk;
    final label = EdrakMotions.footerLabel.of(context);
    return EdrakPress(
      onTap: onTap,
      label: dot ? Texts.newAlert : tab.text,
      selected: lit,
      scale: 1,
      child: Stack(
        children: [
          Positioned.fill(child: EdrakLitPill(lit: lit)),
          Container(
            constraints: const BoxConstraints(minHeight: EdrakTouch.minTarget),
            padding: const EdgeInsets.symmetric(horizontal: EdrakSpace.s14),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                EdrakIcon(tab.icon, color: ink),
                TweenAnimationBuilder<double>(
                  tween: Tween(end: lit ? 1 : 0),
                  duration: label.duration,
                  curve: label.curve,
                  child: Padding(
                    padding: const EdgeInsets.only(left: EdrakSpace.s8),
                    child: Text(
                      tab.text,
                      maxLines: 1,
                      softWrap: false,
                      style: EdrakType.note500.copyWith(color: ink),
                    ),
                  ),
                  builder: (context, value, child) => ClipRect(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      widthFactor: math.max(0, value),
                      child: Opacity(opacity: value.clamp(0, 1), child: child),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (dot && !lit)
            Positioned(
              top: 11,
              right: 11,
              child: Container(
                width: 8,
                height: 8,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: EdrakColours.warn,
                  boxShadow: [
                    BoxShadow(color: EdrakColours.dotRing, spreadRadius: 2),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// One of the two icons of the round button. The other one turns away.
class _Turn extends StatelessWidget {
  const _Turn(this.icon, {required this.shown});

  final EdrakIcons icon;
  final bool shown;

  @override
  Widget build(BuildContext context) {
    final turn = EdrakMotions.footerRoundIcon.of(context);
    final fade = EdrakMotions.fade.of(context);
    final still = shown || reduceMotionOf(context);
    return AnimatedOpacity(
      opacity: shown ? 1 : 0,
      duration: fade.duration,
      curve: fade.curve,
      child: AnimatedRotation(
        turns: still ? 0 : .25,
        duration: turn.duration,
        curve: turn.curve,
        child: AnimatedScale(
          scale: still ? 1 : .5,
          duration: turn.duration,
          curve: turn.curve,
          child: EdrakIcon(icon, color: EdrakColours.ink),
        ),
      ),
    );
  }
}
