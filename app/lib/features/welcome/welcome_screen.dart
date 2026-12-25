import 'dart:math';

import 'package:edrak/design/icons.dart';
import 'package:edrak/design/logo.dart';
import 'package:edrak/design/motion.dart';
import 'package:edrak/design/tokens.dart';
import 'package:edrak/design/typography.dart';
import 'package:edrak/design/widgets/pill_button.dart';
import 'package:edrak/design/widgets/snackbar.dart';
import 'package:edrak/texts.dart';
import 'package:material_ui/material_ui.dart';

/// The first page. It never signs in by itself: [onGoogle] and [onEmail] do.
class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({
    required this.onGoogle,
    required this.onEmail,
    this.onLogo,
    this.busy = false,
    this.problem,
    super.key,
  });

  /// Null when this build has no sign-in with Google.
  final VoidCallback? onGoogle;
  final VoidCallback onEmail;

  /// Opens the menu of the team in the dev build.
  final VoidCallback? onLogo;

  /// A sign-in is running, so the buttons wait.
  final bool busy;

  /// What went wrong, in words for the user.
  final String? problem;

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen>
    with SingleTickerProviderStateMixin {
  late final _intro = AnimationController(
    vsync: this,
    duration: EdrakWelcomeStep.total,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotionOf(context)) {
      _intro.value = 1;
    } else if (_intro.isDismissed) {
      _intro.forward();
    }
  }

  @override
  void dispose() {
    _intro.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final page = MediaQuery.sizeOf(context);
    final edges = MediaQuery.paddingOf(context);
    // iPhone: email only (Q10).
    final google =
        widget.onGoogle != null &&
        Theme.of(context).platform != TargetPlatform.iOS;
    final problem = widget.problem;
    return Scaffold(
      backgroundColor: EdrakColours.bgWelcome,
      body: LayoutBuilder(
        builder: (context, box) => SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: box.maxHeight),
            child: IntrinsicHeight(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  28,
                  // 110 on the phone of the pictures, less on a smaller one.
                  max(
                    edges.top + EdrakSpace.s20,
                    min(110, page.height * 110 / 844),
                  ),
                  28,
                  max(edges.bottom + EdrakSpace.s12, 36),
                ),
                child: AnimatedBuilder(
                  animation: _intro,
                  builder: (context, _) => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // The name under it is read aloud already.
                      ExcludeSemantics(
                        child: GestureDetector(
                          onTap: widget.onLogo,
                          child: EdrakLogoIntro(_intro.value),
                        ),
                      ),
                      const SizedBox(height: 24),
                      // Flutter puts half of the space between letters before the first one.
                      Transform.translate(
                        offset: Offset(
                          -EdrakType.wordmark600.letterSpacing! / 2,
                          0,
                        ),
                        child: const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            Texts.edrak,
                            style: EdrakType.wordmark600,
                          ),
                        ),
                      ),
                      const SizedBox(height: EdrakSpace.s2),
                      Text(
                        Texts.edrakArabic,
                        textDirection: TextDirection.rtl,
                        style: EdrakType.wordmarkAr500.copyWith(
                          color: EdrakColours.welcomeInk2,
                        ),
                      ),
                      const SizedBox(height: 44),
                      ExcludeSemantics(child: _Talk(_intro.value)),
                      const SizedBox(height: EdrakSpace.s20),
                      const Spacer(),
                      _Rise(
                        EdrakWelcomeStep.words.at(_intro.value),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Semantics(
                              header: true,
                              child: const Text(
                                Texts.chatFreely,
                                style: EdrakType.titleBig600,
                              ),
                            ),
                            const SizedBox(height: EdrakSpace.s6),
                            Text(
                              Texts.weCatchTheScams,
                              style: EdrakType.cardLine400.copyWith(
                                color: EdrakColours.welcomeInk2,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 32),
                      if (problem != null) ...[
                        EdrakSnackbar(problem),
                        const SizedBox(height: EdrakSpace.s12),
                      ],
                      if (google) ...[
                        EdrakPillButton(
                          Texts.continueWithGoogle,
                          height: 54,
                          waiting: widget.busy,
                          onTap: widget.onGoogle,
                        ),
                        const SizedBox(height: EdrakSpace.s12),
                      ],
                      EdrakPillButton(
                        Texts.useEmail,
                        height: 54,
                        kind: google
                            ? EdrakPillKind.secondary
                            : EdrakPillKind.primary,
                        onTap: widget.busy ? null : widget.onEmail,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Rise extends StatelessWidget {
  const _Rise(this.value, {required this.child});

  final double value;
  final Widget child;

  @override
  Widget build(BuildContext context) => Transform.translate(
    offset: Offset(0, EdrakWelcomeStep.rise * (1 - value)),
    child: Opacity(opacity: value.clamp(0, 1), child: child),
  );
}

/// Three messages without words, and EDRAK marks the last one.
class _Talk extends StatelessWidget {
  const _Talk(this.played);

  final double played;

  @override
  Widget build(BuildContext context) {
    final line = EdrakWelcomeStep.flagLine.at(played).clamp(0.0, 1.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Rise(
          EdrakWelcomeStep.firstBubble.at(played),
          child: const Align(
            alignment: Alignment.centerLeft,
            child: _Bubble(width: 184, lines: [1, .62]),
          ),
        ),
        const SizedBox(height: EdrakSpace.s10),
        _Rise(
          EdrakWelcomeStep.secondBubble.at(played),
          child: const Align(
            alignment: Alignment.centerRight,
            child: _Bubble(width: 128, lines: [1], mine: true),
          ),
        ),
        const SizedBox(height: EdrakSpace.s10),
        _Rise(
          EdrakWelcomeStep.thirdBubble.at(played),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                const _Bubble(width: 236, lines: [1, .76]),
                Positioned.fill(
                  child: Opacity(
                    opacity: line,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: EdrakColours.flagBg,
                        border: Border.all(
                          color: EdrakColours.flagLine,
                          width: 1.5,
                        ),
                        borderRadius: EdrakRadius.bubbleTheirs,
                      ),
                    ),
                  ),
                ),
                Positioned(top: -12, right: -12, child: _Flag(played)),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.width, required this.lines, this.mine = false});

  final double width;
  final List<double> lines;
  final bool mine;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
    decoration: BoxDecoration(
      color: mine ? EdrakColours.ownBg : EdrakColours.inBg,
      borderRadius: mine ? EdrakRadius.bubbleMine : EdrakRadius.bubbleTheirs,
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (index, part) in lines.indexed) ...[
          if (index > 0) const SizedBox(height: 7),
          FractionallySizedBox(
            widthFactor: part,
            child: Container(
              height: 7,
              decoration: BoxDecoration(
                color: mine ? EdrakColours.ownPh : EdrakColours.ph,
                borderRadius: BorderRadius.circular(EdrakSpace.s4),
              ),
            ),
          ),
        ],
      ],
    ),
  );
}

/// The orange "!". It pops up, and two rings open around it.
class _Flag extends StatelessWidget {
  const _Flag(this.played);

  final double played;

  @override
  Widget build(BuildContext context) {
    final second = EdrakWelcomeStep.secondRing.at(played);
    final ring = second > 0 ? second : EdrakWelcomeStep.firstRing.at(played);
    return Transform.scale(
      scale: EdrakWelcomeStep.flag.at(played),
      child: Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(
          color: EdrakColours.warn,
          shape: BoxShape.circle,
          boxShadow: [
            if (ring > 0 && ring < 1)
              BoxShadow(
                color: EdrakColours.warnPulse.withValues(
                  alpha: EdrakColours.warnPulse.a * (1 - ring),
                ),
                spreadRadius: EdrakWelcomeStep.ring * ring,
              ),
          ],
        ),
        child: const Center(
          child: EdrakIcon(
            EdrakIcons.mark,
            size: 16,
            color: EdrakColours.warnInk,
          ),
        ),
      ),
    );
  }
}
