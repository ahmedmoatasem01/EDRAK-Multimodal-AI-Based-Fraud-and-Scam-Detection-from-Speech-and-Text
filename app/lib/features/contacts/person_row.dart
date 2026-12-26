import 'package:flutter/widgets.dart';

import 'package:edrak/data/local/store_data.dart';
import 'package:edrak/data/models/rest.dart';
import 'package:edrak/design/tokens.dart';
import 'package:edrak/design/typography.dart';
import 'package:edrak/design/widgets/avatar.dart';
import 'package:edrak/design/widgets/press.dart';
import 'package:edrak/design/widgets/typing_dots.dart';
import 'package:edrak/design/widgets/waiting.dart';
import 'package:edrak/features/chats/chat_row.dart';

/// A person in a list, without a message or a call.
class PersonRow extends StatelessWidget {
  const PersonRow(
    this.person, {
    required this.onTap,
    this.note,
    this.label,
    this.end,
    this.side = EdrakSpace.screenSide,
    super.key,
  });

  final Contact person;
  final VoidCallback? onTap;
  final String? note;

  /// Read aloud instead of the name.
  final String? label;

  /// At the end of the row.
  final Widget? end;

  /// The space left and right.
  final double side;

  @override
  Widget build(BuildContext context) => EdrakPress(
    onTap: onTap,
    label: label,
    scale: 1,
    radius: 0,
    pressedGround: EdrakColours.rowPress,
    child: Container(
      constraints: const BoxConstraints(minHeight: 72),
      padding: EdgeInsets.symmetric(horizontal: side, vertical: EdrakSpace.s8),
      child: Row(
        children: [
          EdrakAvatar(person.name, saved: person.saved, tone: person.tone),
          const SizedBox(width: EdrakSpace.s14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PersonName(person, style: EdrakType.body500),
                if (note != null) ...[
                  const SizedBox(height: 3),
                  Text(
                    note!,
                    style: EdrakType.note400.copyWith(color: EdrakColours.ink2),
                  ),
                ],
              ],
            ),
          ),
          if (end != null) ...[const SizedBox(width: EdrakSpace.s14), end!],
        ],
      ),
    ),
  );
}

/// At the end of a row whose request runs.
class RowWaits extends StatelessWidget {
  const RowWaits({super.key});

  @override
  Widget build(BuildContext context) => const EdrakAfterMoment(
    child: Padding(
      padding: EdgeInsets.symmetric(horizontal: EdrakSpace.s12),
      child: EdrakTypingDots(colour: EdrakColours.ink2),
    ),
  );
}
