import 'package:flutter/widgets.dart';

import 'package:edrak/data/local/store_data.dart';
import 'package:edrak/data/models/rest.dart';
import 'package:edrak/design/icons.dart';
import 'package:edrak/design/tokens.dart';
import 'package:edrak/design/typography.dart';
import 'package:edrak/design/widgets/avatar.dart';
import 'package:edrak/design/widgets/press.dart';
import 'package:edrak/design/widgets/typing_dots.dart';
import 'package:edrak/features/shell/times.dart';
import 'package:edrak/texts.dart';

class ChatRow extends StatelessWidget {
  const ChatRow({
    required this.chat,
    required this.person,
    required this.line,
    required this.now,
    required this.onTap,
    super.key,
  });

  final Chat chat;
  final Contact person;

  /// The last message, or the one that was searched for.
  final ChatLine line;
  final DateTime now;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final unread = chat.unread;
    return EdrakPress(
      onTap: onTap,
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
              warned: chat.warned,
            ),
            const SizedBox(width: EdrakSpace.s14),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  PersonName(person, style: EdrakType.body500),
                  const SizedBox(height: 3),
                  if (chat.typing)
                    const _Typing()
                  else
                    _Preview(line, bright: chat.warned),
                ],
              ),
            ),
            const SizedBox(width: EdrakSpace.s14),
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  listTime(context, line.at, now),
                  style: EdrakType.labelSmall400.copyWith(
                    color: switch (chat) {
                      _ when chat.warned => EdrakColours.warnText,
                      _ when unread > 0 => EdrakColours.inkHi,
                      _ => EdrakColours.ink3,
                    },
                  ),
                ),
                if (unread > 0) ...[
                  const SizedBox(height: EdrakSpace.s6),
                  _Unread(unread),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// The name, with the seal of a verified business.
class PersonName extends StatelessWidget {
  const PersonName(this.person, {required this.style, super.key});

  final Contact person;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Flexible(
        child: Text(
          person.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: style,
        ),
      ),
      if (person.verifiedBusiness) ...[
        const SizedBox(width: EdrakSpace.s6),
        const EdrakSeal(),
      ],
    ],
  );
}

class _Preview extends StatelessWidget {
  const _Preview(this.line, {required this.bright});

  final ChatLine line;
  final bool bright;

  @override
  Widget build(BuildContext context) {
    final ink = bright ? EdrakColours.inkHi : EdrakColours.ink2;
    final note = line.note;
    return Row(
      children: [
        if (note != null) ...[
          EdrakIcon(
            EdrakIcons.microphone,
            size: 16,
            color: ink,
            label: Texts.voiceNote(marked: false),
          ),
          const SizedBox(width: EdrakSpace.s6),
        ],
        Flexible(
          child: Text(
            // A new line would hide the rest of the message.
            note == null
                ? line.text!.replaceAll(RegExp(r'\s+'), ' ')
                : lengthOf(note.durationS),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: EdrakType.note400.copyWith(color: ink),
          ),
        ),
      ],
    );
  }
}

class _Typing extends StatelessWidget {
  const _Typing();

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Flexible(
        child: Text(
          Texts.typing,
          maxLines: 1,
          style: EdrakType.note400.copyWith(color: EdrakColours.typing),
        ),
      ),
      const SizedBox(width: EdrakSpace.s6),
      const EdrakTypingDots(),
    ],
  );
}

class _Unread extends StatelessWidget {
  const _Unread(this.count);

  final int count;

  @override
  Widget build(BuildContext context) => Semantics(
    label: Texts.unreadCount(count),
    excludeSemantics: true,
    child: Container(
      constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
      padding: const EdgeInsets.symmetric(horizontal: EdrakSpace.s6),
      decoration: BoxDecoration(
        color: EdrakColours.accent,
        borderRadius: BorderRadius.circular(EdrakRadius.pill),
      ),
      child: Center(
        widthFactor: 1,
        heightFactor: 1,
        child: Text(
          count > 99 ? '99+' : '$count',
          style: EdrakType.labelSmall500.copyWith(
            fontWeight: FontWeight.w600,
            color: EdrakColours.accentInk,
          ),
        ),
      ),
    ),
  );
}
