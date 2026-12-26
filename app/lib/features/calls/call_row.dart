import 'package:flutter/widgets.dart';

import 'package:edrak/data/local/store_data.dart';
import 'package:edrak/data/models/rest.dart';
import 'package:edrak/data/models/server_message.dart';
import 'package:edrak/data/models/values.dart';
import 'package:edrak/design/icons.dart';
import 'package:edrak/design/tokens.dart';
import 'package:edrak/design/typography.dart';
import 'package:edrak/design/widgets/avatar.dart';
import 'package:edrak/design/widgets/press.dart';
import 'package:edrak/features/chats/chat_row.dart';
import 'package:edrak/features/shell/times.dart';
import 'package:edrak/texts.dart';

extension CallFacts on CallItem {
  bool incomingFor(Profile? me) => from != me?.accountId;

  /// They called me, and we never spoke. Declining it myself is not missing it.
  bool missedBy(Profile? me) =>
      incomingFor(me) &&
      durationS <= 0 &&
      endReason != EndReason.declined &&
      endReason != EndReason.noticeDeclined;
}

/// One call. A tap calls the person again.
class CallRow extends StatelessWidget {
  const CallRow({
    required this.call,
    required this.person,
    required this.me,
    required this.now,
    required this.onCall,
    super.key,
  });

  final CallItem call;
  final Contact person;
  final Profile? me;
  final DateTime now;

  /// Null when this person cannot be called.
  final VoidCallback? onCall;

  @override
  Widget build(BuildContext context) {
    final incoming = call.incomingFor(me);
    final missed = call.missedBy(me);
    final time = listTime(context, call.startedAt, now);
    final line = switch (call) {
      _ when call.warned => Texts.warnedAt(time),
      _ when missed => Texts.missedAt(time),
      _ when call.durationS > 0 => Texts.minutes((call.durationS / 60).ceil()),
      CallItem(endReason: EndReason.declined || EndReason.noticeDeclined) =>
        Texts.declinedAt(time),
      CallItem(endReason: EndReason.busy) => Texts.busyAt(time),
      _ => Texts.noAnswerAt(time),
    };
    final style = switch (call) {
      _ when call.warned => EdrakType.note400.copyWith(
        color: EdrakColours.warnText,
      ),
      _ when missed => EdrakType.note500.copyWith(color: EdrakColours.ink),
      _ => EdrakType.note400.copyWith(color: EdrakColours.ink2),
    };
    return EdrakPress(
      onTap: onCall,
      label: '${Texts.callPerson(person.name)}. $line',
      scale: 1,
      radius: 0,
      pressedGround: EdrakColours.rowPress,
      child: Container(
        constraints: const BoxConstraints(minHeight: 72),
        padding: const EdgeInsets.symmetric(
          horizontal: EdrakSpace.screenSide,
          vertical: EdrakSpace.s8,
        ),
        child: Row(
          children: [
            EdrakAvatar(
              person.name,
              saved: person.saved,
              tone: person.tone,
              warned: call.warned,
            ),
            const SizedBox(width: EdrakSpace.s14),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  PersonName(person, style: EdrakType.body500),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      EdrakIcon(
                        missed
                            ? EdrakIcons.callMissed
                            : incoming
                            ? EdrakIcons.callIn
                            : EdrakIcons.callOut,
                        size: 15,
                        color: style.color!,
                      ),
                      const SizedBox(width: EdrakSpace.s6),
                      Flexible(child: Text(line, style: style)),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: EdrakSpace.s14),
            Container(
              width: EdrakTouch.minTarget,
              height: EdrakTouch.minTarget,
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: EdrakColours.btnSoft,
              ),
              child: EdrakIcon(
                EdrakIcons.phone,
                size: 20,
                color: onCall == null ? EdrakColours.ink3 : EdrakColours.ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
