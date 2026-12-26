import 'dart:async';

import 'package:flutter/widgets.dart';

import '../motion.dart';
import '../tokens.dart';
import 'typing_dots.dart';

/// Shows [child] only when the wait is long enough to be noticed, so that a fast answer does not flicker.
class EdrakAfterMoment extends StatefulWidget {
  const EdrakAfterMoment({
    required this.child,
    this.before = const SizedBox.shrink(),
    super.key,
  });

  final Widget child;
  final Widget before;

  @override
  State<EdrakAfterMoment> createState() => _EdrakAfterMomentState();
}

class _EdrakAfterMomentState extends State<EdrakAfterMoment> {
  bool _shown = false;
  late final _timer = Timer(
    EdrakMotions.waitShows,
    () => setState(() => _shown = true),
  );

  @override
  void initState() {
    super.initState();
    _timer;
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _shown ? widget.child : widget.before;
}

/// The three dots of "typing" in the place of [child], in the same size, while a request runs.
class EdrakWaiting extends StatelessWidget {
  const EdrakWaiting({
    required this.child,
    required this.label,
    this.waiting = true,
    super.key,
  });

  final Widget child;

  /// Read aloud with the dots.
  final String label;
  final bool waiting;

  @override
  Widget build(BuildContext context) => waiting
      ? EdrakAfterMoment(
          before: child,
          child: Semantics(
            liveRegion: true,
            label: label,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Visibility.maintain(visible: false, child: child),
                const EdrakTypingDots(colour: EdrakColours.ink2),
              ],
            ),
          ),
        )
      : child;
}

/// The shape of a list that has not come yet. It stands still: something that moves would draw the eye to nothing.
class EdrakLoadingRows extends StatelessWidget {
  const EdrakLoadingRows({
    this.count = 5,
    this.side = EdrakSpace.screenSide,
    super.key,
  });

  final int count;
  final double side;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (var row = 0; row < count; row++)
        Container(
          height: 72,
          padding: EdgeInsets.symmetric(horizontal: side),
          child: Row(
            children: [
              const _Grey(width: 48, height: 48),
              const SizedBox(width: EdrakSpace.s14),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FractionallySizedBox(
                      widthFactor: row.isEven ? .4 : .5,
                      child: const _Grey(height: 12),
                    ),
                    const SizedBox(height: EdrakSpace.s10),
                    FractionallySizedBox(
                      widthFactor: row.isEven ? .8 : .65,
                      child: const _Grey(height: 10),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
    ],
  );
}

class _Grey extends StatelessWidget {
  const _Grey({required this.height, this.width});

  final double height;
  final double? width;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: height,
    decoration: BoxDecoration(
      color: EdrakColours.btnSoft,
      borderRadius: BorderRadius.circular(EdrakRadius.pill),
    ),
  );
}
