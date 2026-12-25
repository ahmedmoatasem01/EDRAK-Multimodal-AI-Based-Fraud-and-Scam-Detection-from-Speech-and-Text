import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import 'package:edrak/data/local/store_data.dart';
import 'package:edrak/data/models/rest.dart';
import 'package:edrak/design/widgets/sheet.dart';
import 'package:edrak/features/profile/menu_row.dart';
import 'package:edrak/router.dart';
import 'package:edrak/texts.dart';

/// "More" over a chat. [onBlock] is null when there is nobody to block.
Future<void> showChatMenu(
  BuildContext context, {
  required Chat chat,
  required Contact person,
  VoidCallback? onBlock,
}) => _menu(context, {
  Texts.reportScam: () => context.push(Routes.missedScam(chat.id)).ignore(),
  Texts.report(person.name): () =>
      context.push(Routes.report(person.accountId)).ignore(),
  person.blocked ? Texts.unblock : Texts.block: ?onBlock,
});

/// A long press on a message. Null when there is nothing to do with it.
VoidCallback? messageMenu(BuildContext context, Chat chat, ChatLine line) {
  final text = line.text;
  final event = line.eventId;
  final rows = {
    if (text != null)
      Texts.copy: () => Clipboard.setData(ClipboardData(text: text)).ignore(),
    // My own words are not a scam against me.
    if (!line.mine && event != null)
      Texts.reportScam: () =>
          context.push(Routes.missedScam(chat.id), extra: event).ignore(),
  };
  return rows.isEmpty ? null : () => _menu(context, rows).ignore();
}

Future<void> _menu(BuildContext context, Map<String, VoidCallback> rows) async {
  final choice = await showEdrakSheet<VoidCallback>(
    context,
    builder: (context) => EdrakSheet(
      children: [
        for (final MapEntry(:key, :value) in rows.entries)
          MenuRow(
            key,
            opensPage: false,
            onTap: () => Navigator.of(context).pop(value),
          ),
      ],
    ),
  );
  if (context.mounted) choice?.call();
}
