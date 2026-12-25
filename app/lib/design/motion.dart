import 'package:flutter/widgets.dart';

/// How long a movement takes and how it runs.
@immutable
class EdrakMotion {
  const EdrakMotion(this.duration, this.curve);

  final Duration duration;
  final Curve curve;

  /// This movement, or the short fade when the person asked for less motion.
  /// The widget must then also fade instead of move, and not repeat.
  EdrakMotion of(BuildContext context) =>
      reduceMotionOf(context) ? EdrakMotions.reduced : this;
}

/// Android's "Remove animations" and the iPhone's "Reduce Motion" are two
/// different flags in Flutter.
bool reduceMotionOf(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context) ||
    MediaQuery.reduceMotionOf(context);

/// The movements of `design/ui_handoff/tokens.json`.
abstract final class EdrakMotions {
  /// Replaces every movement when the person asked for less motion.
  static const reduced = EdrakMotion(
    Duration(milliseconds: 150),
    Curves.easeOut,
  );

  static const double pressScale = .95;
  static const double breatheScale = 1.045;
  static const int warningRingTimes = 2;

  /// So long new buttons in the place of old ones take no tap.
  static const settle = Duration(milliseconds: 600);

  /// Before this nobody notices that something takes time.
  static const waitShows = Duration(milliseconds: 300);
  static const holdRingBack = Duration(milliseconds: 250);

  /// Scale to 0.95 while pressed.
  static const press = EdrakMotion(Duration(milliseconds: 150), Curves.easeOut);

  /// Plain fades.
  static const fade = EdrakMotion(Duration(milliseconds: 300), Curves.easeOut);

  /// A new bubble grows from its corner.
  static const bubbleIn = EdrakMotion(
    Duration(milliseconds: 420),
    Cubic(0.2, 0.8, 0.2, 1),
  );

  /// Warning card grows from the message.
  static const cardIn = EdrakMotion(
    Duration(milliseconds: 400),
    Cubic(0.05, 0.7, 0.1, 1),
  );

  /// Ring around the mark, 2 times, then still.
  static const warningRing = EdrakMotion(
    Duration(milliseconds: 750),
    Curves.easeOut,
  );

  /// Line under the marked words.
  static const markUnderline = EdrakMotion(
    Duration(milliseconds: 700),
    Cubic(0.3, 0.8, 0.3, 1),
  );

  /// Voice-note bars while playing.
  static const voiceBars = EdrakMotion(
    Duration(milliseconds: 600),
    Curves.easeInOut,
  );

  /// Hold to send; goes back in 250 ms on release.
  static const holdRing = EdrakMotion(
    Duration(milliseconds: 1500),
    Curves.linear,
  );

  /// Label opens.
  static const footerLabel = EdrakMotion(
    Duration(milliseconds: 450),
    Cubic(0.3, 1.3, 0.5, 1),
  );

  /// Lit pill moves.
  static const footerPill = EdrakMotion(
    Duration(milliseconds: 450),
    Cubic(0.3, 1.45, 0.5, 1),
  );

  /// Pencil turns into the call icon.
  static const footerRoundIcon = EdrakMotion(
    Duration(milliseconds: 450),
    Cubic(0.3, 1.4, 0.5, 1),
  );

  /// Chats list to Calls list.
  static const listSwap = EdrakMotion(
    Duration(milliseconds: 280),
    Cubic(0.2, 0.8, 0.2, 1),
  );

  /// How far a page rises then. From `design/ui_handoff/source/Chats.dc.html`.
  static const double listSwapRise = 8;

  /// Repeats while the other person types.
  static const typingDots = EdrakMotion(
    Duration(milliseconds: 1200),
    Curves.easeInOut,
  );

  /// Scale up to 1.045, repeats.
  static const callBreatheCalm = EdrakMotion(
    Duration(milliseconds: 2600),
    Curves.easeInOut,
  );

  /// Scale up to 1.045, repeats.
  static const callBreatheWarning = EdrakMotion(
    Duration(milliseconds: 2200),
    Curves.easeInOut,
  );

  /// Repeats while the call is checked.
  static const callListeningBars = EdrakMotion(
    Duration(milliseconds: 1100),
    Curves.easeInOut,
  );

  /// Cross-fade from calm light to ember glow.
  static const callToWarning = EdrakMotion(
    Duration(milliseconds: 500),
    Curves.easeOut,
  );

  /// One circle runs out of the picture when a call gets a warning. From the
  /// approved call screen; `tokens.json` does not name it.
  static const callRipple = EdrakMotion(
    Duration(milliseconds: 900),
    Cubic(0.2, 0.8, 0.2, 1),
  );

  /// Rows rise one after the other.
  static const helpRowsIn = EdrakMotion(
    Duration(milliseconds: 500),
    Cubic(0.2, 1, 0.3, 1),
  );

  /// Progress bar.
  static const helpProgress = EdrakMotion(
    Duration(milliseconds: 500),
    Cubic(0.3, 1.2, 0.5, 1),
  );

  /// Tick appears.
  static const helpTick = EdrakMotion(
    Duration(milliseconds: 400),
    Cubic(0.3, 1.6, 0.5, 1),
  );

  /// Once when the screen opens.
  static const shieldOrb = EdrakMotion(
    Duration(milliseconds: 1100),
    Curves.easeOut,
  );

  /// The alef draws.
  static const welcomeAlef = EdrakMotion(
    Duration(milliseconds: 500),
    Curves.easeOut,
  );

  /// The dot drops.
  static const welcomeDot = EdrakMotion(
    Duration(milliseconds: 700),
    Cubic(0.3, 0.7, 0.4, 1),
  );

  /// Halo opens.
  static const welcomeHalo = EdrakMotion(
    Duration(milliseconds: 900),
    Curves.easeOut,
  );

  /// Buttons appear.
  static const welcomePop = EdrakMotion(
    Duration(milliseconds: 500),
    Cubic(0.3, 1.6, 0.5, 1),
  );
}

/// When each part of the Welcome page comes in. From `design/ui_handoff/source/Welcome.dc.html`; `tokens.json` lists only
/// the four movements of the logo.
enum EdrakWelcomeStep {
  alef(150, EdrakMotions.welcomeAlef),
  dot(550, EdrakMotions.welcomeDot),
  words(1100, EdrakMotion(Duration(milliseconds: 600), _out)),
  firstBubble(1350, _bubble),
  secondBubble(1600, _bubble),
  thirdBubble(1850, _bubble),
  flagLine(2500, EdrakMotion(Duration(milliseconds: 500), Curves.ease)),
  flag(2500, EdrakMotions.welcomePop),
  firstRing(3000, _ring),
  secondRing(3800, _ring);

  const EdrakWelcomeStep(this.start, this.motion);

  static const _out = Cubic(0.2, 0.8, 0.2, 1);
  static const _bubble = EdrakMotion(Duration(milliseconds: 500), _out);
  static const _ring = EdrakMotion(Duration(milliseconds: 800), Curves.easeOut);

  /// All of it, once.
  static const total = Duration(milliseconds: 4600);

  /// How far words and bubbles rise.
  static const double rise = 14;

  /// How far the rings of the flag open.
  static const double ring = 14;

  final int start;
  final EdrakMotion motion;

  /// From 0 to 1 while [played] of [total] is over. It may pass 1 for a moment.
  double at(double played) {
    final gone = played * total.inMilliseconds - start;
    final part = (gone / motion.duration.inMilliseconds).clamp(0.0, 1.0);
    return motion.curve.transform(part);
  }
}
