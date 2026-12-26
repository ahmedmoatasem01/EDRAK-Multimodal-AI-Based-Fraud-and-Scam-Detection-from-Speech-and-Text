import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:edrak/data/local/store.dart';
import 'package:edrak/data/local/store_data.dart';
import 'package:edrak/data/models/decision.dart';
import 'package:edrak/data/models/values.dart';
import 'package:edrak/design/icons.dart';
import 'package:edrak/design/motion.dart';
import 'package:edrak/design/tokens.dart';
import 'package:edrak/design/typography.dart';
import 'package:edrak/design/widgets/pill_button.dart';
import 'package:edrak/design/widgets/press.dart';
import 'package:edrak/design/widgets/snackbar.dart';
import 'package:edrak/design/widgets/step_row.dart';
import 'package:edrak/features/help/bank_number.dart';
import 'package:edrak/features/help/help_steps.dart';
import 'package:edrak/features/help/help_ticks.dart';
import 'package:edrak/features/protection/warning_texts.dart';
import 'package:edrak/features/shell/edges.dart';
import 'package:edrak/router.dart';
import 'package:edrak/texts.dart';

/// What to do after something was handed over.
class HelpScreen extends ConsumerStatefulWidget {
  const HelpScreen(this.conversationId, {super.key});

  final String conversationId;

  @override
  ConsumerState<HelpScreen> createState() => _HelpScreenState();
}

class _HelpScreenState extends ConsumerState<HelpScreen> {
  /// What the page speaks about. "I shared it" opens it before the server has answered: then it is the request itself.
  /// What comes later in the chat does not change the page, only a newer HELP NOW does.
  Decision? _about;
  bool _noNumber = false;

  Decision? _look(Decision? now) {
    if (now == null) return _about;
    if (_about == null || now.level == Level.helpNow) _about = now;
    return _about;
  }

  Future<void> _call() async {
    final called = await callMyBank(ref);
    if (mounted) setState(() => _noNumber = !called);
  }

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(storeProvider);
    final id = widget.conversationId;
    final chat = data.chats[id] ?? Chat(id);
    final person = data.personOf(chat);
    final about = _look(chat.current);
    final done = about == null ? const [Ask.other] : doneThings(about);
    final rows = helpRows(done);
    ref.watch(helpTicksProvider);
    final ticks = ref.read(helpTicksProvider.notifier);
    final marks = [for (final row in rows) ticks.isDone(id, row)];
    final next = marks.indexOf(false);

    return Scaffold(
      backgroundColor: EdrakColours.bgHelp,
      body: Padding(
        padding: EdgeInsets.only(bottom: bottomEdge(context, 28)),
        child: Column(
          children: [
            Expanded(
              child: LayoutBuilder(
                builder: (context, box) => SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: box.maxHeight),
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        20,
                        topEdge(context) + 1,
                        20,
                        0,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          _Steps(
                            title: done.first.helpTitle,
                            rows: rows,
                            marks: marks,
                            next: next,
                            onClose: () => context.canPop()
                                ? context.pop()
                                : context.go(Routes.chats),
                            onMark: (i) =>
                                ticks.mark(id, rows[i], done: !marks[i]),
                            onCall: _call,
                          ),
                          Padding(
                            padding: const EdgeInsets.only(top: EdrakSpace.s20),
                            child: EdrakPillButton(
                              person == null
                                  ? Texts.reportScam
                                  : Texts.report(person.name),
                              icon: EdrakIcons.flag,
                              kind: EdrakPillKind.plain,
                              wide: false,
                              onTap: () => context.push(
                                person == null
                                    ? Routes.missedScam(id)
                                    : Routes.report(person.accountId),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (_noNumber)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                child: EdrakSnackbar(
                  Texts.numberOnCard,
                  action: Texts.ok,
                  onAction: () => setState(() => _noNumber = false),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Steps extends StatelessWidget {
  const _Steps({
    required this.title,
    required this.rows,
    required this.marks,
    required this.next,
    required this.onClose,
    required this.onMark,
    required this.onCall,
  });

  final String title;
  final List<HelpRow> rows;
  final List<bool> marks;

  /// The first step that is not done. -1 when all are.
  final int next;
  final VoidCallback onClose;
  final ValueChanged<int> onMark;
  final VoidCallback onCall;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Transform.translate(
        offset: const Offset(-12, 0),
        child: EdrakPress(
          onTap: onClose,
          label: Texts.close,
          child: const EdrakIcon(
            EdrakIcons.close,
            size: 22,
            color: EdrakColours.helpInk,
          ),
        ),
      ),
      const SizedBox(height: 24),
      _Rise(child: _head()),
      const SizedBox(height: 28),
      _Progress(done: marks.where((done) => done).length, of: rows.length),
      const SizedBox(height: EdrakSpace.s16),
      for (final (i, row) in rows.indexed)
        Padding(
          key: ValueKey(row),
          padding: EdgeInsets.only(top: i == 0 ? 0 : EdrakSpace.s10),
          child: _Rise(
            place: i + 1,
            child: EdrakStepRow(
              row.step.text,
              number: i + 1,
              state: marks[i]
                  ? EdrakStepState.done
                  : i == next
                  ? EdrakStepState.current
                  : EdrakStepState.todo,
              onMark: () => onMark(i),
              onCall: row.step.calls ? onCall : null,
            ),
          ),
        ),
    ],
  );

  Widget _head() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Container(
        width: 60,
        height: 60,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: EdrakColours.helpIconBg,
          boxShadow: [EdrakShadows.helpHalo.box],
        ),
        child: const EdrakIcon(
          EdrakIcons.mark,
          size: 30,
          color: EdrakColours.helpIconInk,
        ),
      ),
      const SizedBox(height: 28),
      Semantics(
        header: true,
        child: Text(
          title,
          style: EdrakType.titleScreen600.copyWith(color: EdrakColours.helpInk),
        ),
      ),
      const SizedBox(height: EdrakSpace.s6),
      Text(
        Texts.doTheseNow,
        style: EdrakType.body400.copyWith(
          height: 24 / 16,
          color: EdrakColours.helpInk2,
        ),
      ),
    ],
  );
}

class _Progress extends StatelessWidget {
  const _Progress({required this.done, required this.of});

  final int done;
  final int of;

  @override
  Widget build(BuildContext context) {
    final motion = EdrakMotions.helpProgress.of(context);
    return Row(
      children: [
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(EdrakRadius.pill),
            child: Container(
              height: 6,
              color: EdrakColours.helpTrack,
              alignment: AlignmentDirectional.centerStart,
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: done / of),
                duration: motion.duration,
                curve: motion.curve,
                // The curve swings a little over its end.
                builder: (_, value, child) => FractionallySizedBox(
                  widthFactor: value.clamp(0, 1),
                  child: child,
                ),
                child: const DecoratedBox(
                  decoration: ShapeDecoration(
                    color: EdrakColours.helpFill,
                    shape: StadiumBorder(),
                  ),
                  child: SizedBox.expand(),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: EdrakSpace.s12),
        Semantics(
          liveRegion: true,
          child: Text(
            Texts.progress(done, of),
            style: EdrakType.label400.copyWith(
              color: EdrakColours.helpCount,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}

/// Comes up from below once, the rows one after the other.
class _Rise extends StatelessWidget {
  const _Rise({required this.child, this.place = 0});

  final int place;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final less = reduceMotionOf(context);
    final motion = EdrakMotions.helpRowsIn.of(context);
    final wait = less ? 0 : 120 * place;
    final all = motion.duration.inMilliseconds + wait;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: all),
      curve: Interval(wait / all, 1, curve: motion.curve),
      builder: (_, value, child) => Transform.translate(
        offset: Offset(0, less ? 0 : 24 * (1 - value)),
        child: Opacity(opacity: value.clamp(0, 1), child: child),
      ),
      child: child,
    );
  }
}
