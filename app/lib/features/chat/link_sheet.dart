import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:edrak/data/local/store.dart';
import 'package:edrak/data/models/values.dart';
import 'package:edrak/design/tokens.dart';
import 'package:edrak/design/typography.dart';
import 'package:edrak/design/widgets/pill_button.dart';
import 'package:edrak/design/widgets/sheet.dart';
import 'package:edrak/features/chat/links.dart';
import 'package:edrak/texts.dart';

Future<void> showLinkSheet(
  BuildContext context, {
  required String chatId,
  required String lineId,
  required FoundLink link,
}) => showEdrakSheet<void>(
  context,
  builder: (_) => LinkSheet(chatId: chatId, lineId: lineId, link: link),
);

String riskLine(FoundLink link) => switch (link.risk) {
  null => Texts.linkNotChecked,
  LinkRisk.low => Texts.linkNoRisk,
  _ when link.copies != null => Texts.linkCopies(link.copies!),
  _ => Texts.linkNew,
};

/// What is known about a link, before the person decides to open it.
class LinkSheet extends ConsumerStatefulWidget {
  const LinkSheet({
    required this.chatId,
    required this.lineId,
    required this.link,
    super.key,
  });

  final String chatId;
  final String lineId;
  final FoundLink link;

  @override
  ConsumerState<LinkSheet> createState() => _LinkSheetState();
}

class _LinkSheetState extends ConsumerState<LinkSheet> {
  bool _failed = false;

  Future<void> _open(Uri address) async {
    final opened = await ref.read(linkOpenerProvider)(address);
    if (!mounted) return;
    opened ? Navigator.of(context).pop() : setState(() => _failed = true);
  }

  void _copy(FoundLink link) {
    unawaited(Clipboard.setData(ClipboardData(text: link.text)));
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    // The answer can come while the sheet is open, also a worse one. Then "Open" goes away.
    final chat = ref.watch(
      storeProvider.select((data) => data.chats[widget.chatId]),
    );
    final line = chat?.lines
        .where((line) => line.id == widget.lineId)
        .firstOrNull;
    final link = line == null
        ? widget.link
        : linksOf(
                chat!,
                line,
              ).where((link) => link.start == widget.link.start).firstOrNull ??
              widget.link;
    final address = link.address;
    final calm = link.risk == LinkRisk.low;
    return EdrakSheet(
      title: link.site,
      children: [
        Semantics(
          liveRegion: true,
          child: Text(
            _failed ? Texts.wentWrong : riskLine(link),
            style: EdrakType.body400.copyWith(
              color: calm && !_failed
                  ? EdrakColours.ink2
                  : EdrakColours.cautionText,
            ),
          ),
        ),
        const SizedBox(height: EdrakSpace.s20),
        Row(
          children: [
            Expanded(
              child: EdrakPillButton(
                Texts.copy,
                height: 54,
                kind: EdrakPillKind.secondary,
                onTap: () => _copy(link),
              ),
            ),
            if (address != null) ...[
              const SizedBox(width: EdrakSpace.s12),
              Expanded(
                child: EdrakPillButton(
                  Texts.open,
                  height: 54,
                  // Opening is not the thing to do before the site is known.
                  kind: calm ? EdrakPillKind.primary : EdrakPillKind.secondary,
                  onTap: () => _open(address),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}
