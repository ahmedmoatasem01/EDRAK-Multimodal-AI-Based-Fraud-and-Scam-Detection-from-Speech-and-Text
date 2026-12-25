import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:edrak/data/local/current_call.dart';
import 'package:edrak/data/local/store.dart';
import 'package:edrak/data/local/store_data.dart';
import 'package:edrak/data/models/rest.dart';
import 'package:edrak/data/models/values.dart';
import 'package:edrak/design/icons.dart';
import 'package:edrak/design/tokens.dart';
import 'package:edrak/design/typography.dart';
import 'package:edrak/design/widgets/one_line.dart';
import 'package:edrak/design/widgets/settle.dart';
import 'package:edrak/design/widgets/call_circles.dart';
import 'package:edrak/design/widgets/call_dock.dart';
import 'package:edrak/design/widgets/press.dart';
import 'package:edrak/design/widgets/status_chip.dart';
import 'package:edrak/features/call/call_notice.dart';
import 'package:edrak/features/call/call_time.dart';
import 'package:edrak/features/chat/standing.dart';
import 'package:edrak/features/protection/call_warning.dart';
import 'package:edrak/features/protection/details_sheet.dart';
import 'package:edrak/features/shell/edges.dart';
import 'package:edrak/router.dart';
import 'package:edrak/texts.dart';

/// "Protected" only while the server checks this call with a real speech model, and says so now (rule R10).
EdrakCallStatus callStatusOf(StoreData data, CurrentCall call) =>
    call.checked && data.checking.calls == PartState.on
    ? call.warning == null
          ? EdrakCallStatus.protected
          : EdrakCallStatus.flagged
    : EdrakCallStatus.notChecked;

/// What happens while nobody can talk yet, or no longer. Null while they talk.
String? callLineOf(CurrentCall call) => switch (call.state) {
  // The question stands there.
  _ when call.noticeOpen => null,
  CallState.ringing when call.incoming || call.callId != null => Texts.ringing,
  CallState.ringing => Texts.calling,
  CallState.answered || CallState.connecting => Texts.connecting,
  CallState.connected => call.reconnecting ? Texts.reconnecting : null,
  CallState.ended when call.offline => Texts.noConnection,
  CallState.ended when call.deaf => Texts.noMicrophone,
  CallState.ended when call.connectedAt == null && !call.incoming =>
    switch (call.endReason) {
      EndReason.busy => Texts.busy,
      EndReason.missed => Texts.noAnswer,
      EndReason.declined || EndReason.noticeDeclined => Texts.declined,
      _ => Texts.callEnded,
    },
  CallState.ended => Texts.callEnded,
};

class CallScreen extends ConsumerStatefulWidget {
  const CallScreen({super.key});

  @override
  ConsumerState<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends ConsumerState<CallScreen> {
  /// Stays on the page while it goes away.
  CurrentCall? _last;

  void _leave() {
    if (!mounted || !(ModalRoute.isCurrentOf(context) ?? false)) return;
    context.canPop() ? context.pop() : context.go(Routes.chats);
  }

  void _toChat(String conversationId) {
    final chat = Routes.chat(conversationId);
    final pages = GoRouter.of(context)
        .routerDelegate
        .currentConfiguration
        .matches;
    final below = pages.length < 2 ? null : pages[pages.length - 2];
    if (below?.matchedLocation == chat) {
      context.pop();
    } else {
      context.pushReplacement(chat);
    }
  }

  /// The buttons, and with them the notice of rule R3.
  Widget _bottom(StoreData data, CurrentCall call) {
    final store = ref.read(storeProvider.notifier);
    final checks = data.checking.calls == PartState.on;
    if (call.noticeOpen) {
      return EdrakSettle(
        key: const ValueKey('notice'),
        child: CallNoticePanel(
          checks: checks,
          onAccept: store.acceptNotice,
          onDecline: store.declineNotice,
        ),
      );
    }
    final rings = call.incoming && call.state == CallState.ringing;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // On a locked phone this is the only place where it can stand before the answer.
        if (rings || call.noticeAgain) ...[
          CallNoticeText(checks: checks),
          const SizedBox(height: EdrakSpace.s12),
        ],
        EdrakSettle(
          key: ValueKey(rings ? 'rings' : 'call'),
          child: rings
              ? EdrakRingDock(
                  onDecline: store.endCall,
                  onAnswer: store.answerCall,
                )
              : EdrakCallDock(
                  warned: call.warning != null,
                  speaker: call.speaker,
                  muted: call.muted,
                  onSpeaker: store.switchSpeaker,
                  onMute: store.switchMute,
                  onEnd: store.endCall,
                ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(storeProvider);
    // Asked here, so that this page also leaves when another page above it closes.
    final inFront = ModalRoute.isCurrentOf(context) ?? false;
    if (data.call == null && inFront) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _leave());
    }
    final call = _last = data.call ?? _last;
    return PopScope(
      onPopInvokedWithResult: (popped, _) {
        // Going back is a "no" to a call that did not start.
        if (popped && (ref.read(storeProvider).call?.notStarted ?? false)) {
          ref.read(storeProvider.notifier).declineNotice();
        }
      },
      child: Scaffold(
        backgroundColor: EdrakColours.bgCall,
        body: call == null ? null : _page(data, call),
      ),
    );
  }

  Widget _page(StoreData data, CurrentCall call) {
    final store = ref.read(storeProvider.notifier);
    final chat = data.chats[call.conversationId] ?? Chat(call.conversationId);
    final person = data.personOf(chat);
    return ClipRect(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          topEdge(context) + 1,
          16,
          bottomEdge(context, 28),
        ),
        child: CustomMultiChildLayout(
          delegate: _CallLayout(MediaQuery.textScalerOf(context)),
          // The circles are far larger than their place, so everything else is painted after them.
          children: [
            LayoutId(
              id: _Part.person,
              child: _Person(
                person: person,
                call: call,
                standing: person == null ? null : standingOf(person, chat),
              ),
            ),
            LayoutId(id: _Part.dock, child: _bottom(data, call)),
            if (call.warning case final warning?)
              LayoutId(
                id: _Part.warning,
                child: SingleChildScrollView(
                  // The shadow of the card is larger than the card.
                  clipBehavior: Clip.none,
                  child: CallWarning(
                    warning,
                    hidden: call.hidden,
                    onHelp: () => context.push(Routes.help(chat.id)),
                    onDetails: () => showDetails(
                      context,
                      warning,
                      onNotScam: store.hideCallWarning,
                    ),
                  ),
                ),
              ),
            LayoutId(
              id: _Part.top,
              child: Row(
                children: [
                  Transform.translate(
                    offset: const Offset(-4, 0),
                    child: EdrakPress(
                      onTap: call.notStarted
                          ? store.declineNotice
                          : () => _toChat(call.conversationId),
                      label: Texts.backToChat,
                      child: const EdrakIcon(
                        EdrakIcons.down,
                        size: 24,
                        color: EdrakColours.ink,
                      ),
                    ),
                  ),
                  const Spacer(),
                  if (call.state == CallState.connected)
                    EdrakStatusChip(callStatusOf(data, call)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

enum _Part { person, dock, warning, top }

/// The top line, the warning under it, the buttons at the bottom, and the person in the middle of the rest.
class _CallLayout extends MultiChildLayoutDelegate {
  _CallLayout(TextScaler text) : _name = text.scale(74) + 24;

  /// What the name and the line under it need. With large text that line breaks into two.
  final double _name;

  @override
  void performLayout(Size size) {
    final wide = BoxConstraints.tightFor(width: size.width);
    var top = layoutChild(_Part.top, wide).height;
    positionChild(_Part.top, Offset.zero);
    final dock = layoutChild(
      _Part.dock,
      wide.copyWith(maxHeight: max(0, size.height - top - _name)),
    ).height;
    positionChild(_Part.dock, Offset(0, size.height - dock));
    if (hasChild(_Part.warning)) {
      // On a small phone with large text the card scrolls. The name of the person always stays.
      const gap = 12.0;
      final most = max(0.0, size.height - dock - top - gap - _name);
      final warning = layoutChild(
        _Part.warning,
        wide.copyWith(maxHeight: most),
      );
      positionChild(_Part.warning, Offset(0, top + gap));
      top += gap + warning.height;
    }
    final rest = Size(size.width, max(0, size.height - dock - top));
    layoutChild(_Part.person, BoxConstraints.tight(rest));
    positionChild(_Part.person, Offset(0, top));
  }

  @override
  bool shouldRelayout(_CallLayout old) => old._name != _name;
}

Widget _together(bool rings, Widget child) =>
    rings ? Semantics(container: true, liveRegion: true, child: child) : child;

class _Person extends StatelessWidget {
  const _Person({
    required this.person,
    required this.call,
    required this.standing,
  });

  final Contact? person;
  final CurrentCall call;
  final ({String text, bool careful})? standing;

  @override
  Widget build(BuildContext context) {
    final standing = this.standing;
    final since = call.connectedAt;
    final line = callLineOf(call);
    final warned = call.warning != null;
    final rings = call.incoming && call.state == CallState.ringing;
    final quiet = EdrakType.buttonSmall500.copyWith(
      fontWeight: FontWeight.w400,
      color: warned ? EdrakColours.cwInk2 : EdrakColours.ink2,
    );
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            clipBehavior: Clip.none,
            child: EdrakCallCircles(
              person?.name ?? '',
              saved: person?.saved ?? true,
              warned: warned,
            ),
          ),
        ),
        SizedBox(height: warned ? EdrakSpace.s16 : EdrakSpace.s20),
        // Who calls is read at once, not only that it rings.
        _together(
          rings,
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              EdrakOneLine(
                person?.name ?? '',
                textAlign: TextAlign.center,
                style: EdrakType.titleScreen600,
              ),
              const SizedBox(height: EdrakSpace.s6),
              Wrap(
                spacing: EdrakSpace.s10,
                alignment: WrapAlignment.center,
                children: [
                  if (standing != null)
                    Text(
                      standing.text,
                      style: quiet.copyWith(
                        color: standing.careful
                            ? EdrakColours.cautionText
                            : quiet.color,
                      ),
                    ),
                  if (line != null)
                    rings
                        ? Text(line, style: quiet)
                        : Semantics(
                            liveRegion: true,
                            child: Text(
                              line,
                              textAlign: TextAlign.center,
                              style: quiet,
                            ),
                          )
                  else if (since != null)
                    CallTime(since, style: quiet),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
