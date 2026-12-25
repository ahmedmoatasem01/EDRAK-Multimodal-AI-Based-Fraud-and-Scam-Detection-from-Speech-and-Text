import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';

import '../../texts.dart';
import '../icons.dart';
import '../motion.dart';
import '../tokens.dart';
import '../typography.dart';
import 'press.dart';

enum EdrakStepState { current, todo, done }

/// One row of Help now. The circle marks the step as done, also by mistake and
/// back again.
class EdrakStepRow extends StatelessWidget {
  const EdrakStepRow(
    this.text, {
    required this.number,
    required this.state,
    required this.onMark,
    this.onCall,
    super.key,
  });

  final String text;
  final int number;
  final EdrakStepState state;
  final VoidCallback onMark;

  /// Shows the "Call" button.
  final VoidCallback? onCall;

  @override
  Widget build(BuildContext context) {
    final current = state == EdrakStepState.current;
    final done = state == EdrakStepState.done;
    final ink = current ? EdrakColours.helpCurInk : EdrakColours.helpInk;
    final motion = EdrakMotions.fade.of(context);
    final tick = EdrakMotions.helpTick.of(context);
    return AnimatedContainer(
      duration: motion.duration,
      curve: motion.curve,
      constraints: const BoxConstraints(minHeight: 68),
      padding: const EdgeInsets.fromLTRB(4, 9, 12, 9),
      decoration: BoxDecoration(
        color: current ? EdrakColours.helpCur : EdrakColours.helpRow,
        border: Border.all(
          color: current ? EdrakColours.helpCurLine : EdrakColours.helpRowLine,
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Semantics(
        container: true,
        explicitChildNodes: true,
        child: Row(
          children: [
            _Read(
              after: 2,
              child: EdrakPress(
                onTap: onMark,
                label: done
                    ? Texts.stepNotDone(number)
                    : Texts.stepDone(number),
                toggled: done,
                child: AnimatedContainer(
                  duration: motion.duration,
                  curve: motion.curve,
                  width: 30,
                  height: 30,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: done ? EdrakColours.helpDone : EdrakColours.fade0,
                    border: Border.all(
                      width: 1.5,
                      color: switch (state) {
                        EdrakStepState.done => EdrakColours.helpDone,
                        EdrakStepState.current => EdrakColours.helpCurInk,
                        EdrakStepState.todo => EdrakColours.helpTodoLine,
                      },
                    ),
                  ),
                  child: done
                      ? TweenAnimationBuilder<double>(
                          tween: Tween(
                            begin: reduceMotionOf(context) ? 1 : 0,
                            end: 1,
                          ),
                          duration: tick.duration,
                          curve: tick.curve,
                          builder: (context, value, child) =>
                              Transform.scale(scale: value, child: child),
                          child: const EdrakIcon(
                            EdrakIcons.tick,
                            size: 17,
                            color: EdrakColours.helpTick,
                          ),
                        )
                      : Text(
                          '$number',
                          textScaler: TextScaler.noScaling,
                          style: EdrakType.label500.copyWith(
                            fontWeight: FontWeight.w600,
                            color: ink,
                          ),
                        ),
                ),
              ),
            ),
            const SizedBox(width: EdrakSpace.s6),
            Expanded(
              child: _Read(
                after: 0,
                child: Text(
                  text,
                  style: (done ? EdrakType.body400 : EdrakType.body600)
                      .copyWith(color: done ? EdrakColours.helpDoneTitle : ink),
                ),
              ),
            ),
            if (onCall != null) ...[
              const SizedBox(width: EdrakSpace.s8),
              _Read(
                after: 1,
                child: _CallButton(current: current, onTap: onCall!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The step is read first, then "Call", and the circle last.
class _Read extends StatelessWidget {
  const _Read({required this.after, required this.child});

  final double after;
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      Semantics(container: true, sortKey: OrdinalSortKey(after), child: child);
}

class _CallButton extends StatelessWidget {
  const _CallButton({required this.current, required this.onTap});

  final bool current;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ink = current ? EdrakColours.helpCurCtaInk : EdrakColours.helpCtaInk;
    return EdrakPress(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 44),
        padding: const EdgeInsets.symmetric(horizontal: EdrakSpace.s16),
        decoration: BoxDecoration(
          color: current ? EdrakColours.helpCurCta : EdrakColours.helpCta,
          borderRadius: BorderRadius.circular(EdrakRadius.pill),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            EdrakIcon(EdrakIcons.phone, size: 18, stroke: 1.9, color: ink),
            const SizedBox(width: EdrakSpace.s6),
            Text(
              Texts.call,
              style: EdrakType.note500.copyWith(
                fontWeight: FontWeight.w600,
                color: ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
