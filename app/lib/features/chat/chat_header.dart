import 'dart:math';
import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import 'package:edrak/data/local/store_data.dart';
import 'package:edrak/data/models/rest.dart';
import 'package:edrak/design/icons.dart';
import 'package:edrak/design/tokens.dart';
import 'package:edrak/design/typography.dart';
import 'package:edrak/design/widgets/avatar.dart';
import 'package:edrak/design/widgets/press.dart';
import 'package:edrak/features/chat/standing.dart';
import 'package:edrak/features/chats/chat_row.dart';
import 'package:edrak/features/shell/edges.dart';
import 'package:edrak/texts.dart';

/// The glass bar over a chat: back, the person, call, more.
class ChatHeader extends StatelessWidget {
  const ChatHeader({
    required this.person,
    required this.chat,
    required this.onBack,
    required this.onPerson,
    required this.onCall,
    required this.onMore,
    super.key,
  });

  final Contact? person;
  final Chat? chat;
  final VoidCallback onBack;
  final VoidCallback onPerson;

  /// Null when this person cannot be called.
  final VoidCallback? onCall;
  final VoidCallback onMore;

  /// How much of the page it covers. Large text makes it higher.
  static double heightOf(BuildContext context) {
    final text = MediaQuery.textScalerOf(context);
    final lines = text.scale(16) * 22 / 16 + text.scale(12) * 16 / 12;
    return topEdge(context) + 2 + max(51, lines);
  }

  @override
  Widget build(BuildContext context) {
    final person = this.person;
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Container(
          padding: EdgeInsets.fromLTRB(2, topEdge(context) + 1, 4, 0),
          decoration: const BoxDecoration(
            color: EdrakColours.head,
            border: Border(bottom: BorderSide(color: EdrakColours.headLine)),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 51),
            child: Row(
              children: [
                _Button(EdrakIcons.back, Texts.back, 24, onBack),
                if (person == null)
                  const Spacer()
                else
                  Expanded(
                    child: EdrakPress(
                      onTap: onPerson,
                      scale: 1,
                      radius: EdrakRadius.small,
                      child: _Person(person, standingOf(person, chat)),
                    ),
                  ),
                if (person != null) ...[
                  _Button(EdrakIcons.phone, Texts.call, 22, onCall),
                  _Button(EdrakIcons.more, Texts.more, 22, onMore),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Person extends StatelessWidget {
  const _Person(this.person, this.standing);

  final Contact person;
  final ({String text, bool careful})? standing;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      EdrakAvatar(
        person.name,
        size: 40,
        saved: person.saved,
        tone: person.tone,
      ),
      const SizedBox(width: EdrakSpace.s10),
      Expanded(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PersonName(person, style: EdrakType.body600),
            if (standing case (:final text, :final careful))
              Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: EdrakType.labelSmall400.copyWith(
                  color: careful ? EdrakColours.cautionText : EdrakColours.ink2,
                ),
              ),
          ],
        ),
      ),
    ],
  );
}

class _Button extends StatelessWidget {
  const _Button(this.icon, this.label, this.size, this.onTap);

  final EdrakIcons icon;
  final String label;
  final double size;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => EdrakPress(
    onTap: onTap,
    label: label,
    child: EdrakIcon(
      icon,
      size: size,
      color: onTap == null ? EdrakColours.ink3 : EdrakColours.ink,
    ),
  );
}
