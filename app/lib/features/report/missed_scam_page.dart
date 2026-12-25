import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import 'package:edrak/data/local/store.dart';
import 'package:edrak/data/local/store_data.dart';
import 'package:edrak/design/icons.dart';
import 'package:edrak/design/tokens.dart';
import 'package:edrak/design/typography.dart';
import 'package:edrak/design/widgets/check_row.dart';
import 'package:edrak/design/widgets/empty_state.dart';
import 'package:edrak/design/widgets/pill_button.dart';
import 'package:edrak/features/contacts/person_row.dart';
import 'package:edrak/features/join/signed_in.dart';
import 'package:edrak/features/report/report_saved.dart';
import 'package:edrak/features/shell/form_page.dart';
import 'package:edrak/features/shell/loading.dart';
import 'package:edrak/features/shell/times.dart';
import 'package:edrak/router.dart';
import 'package:edrak/texts.dart';

/// From Shield: first the chat.
class MissedScamChatsPage extends ConsumerWidget {
  const MissedScamChatsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(storeProvider);
    final chats =
        data.chats.values.where((chat) => reportable(chat).isNotEmpty).toList()
          ..sort((a, b) => b.last!.at.compareTo(a.last!.at));
    return FormPage(
      title: Texts.reportScam,
      onBack: context.pop,
      buttons: const [],
      children: [
        if (chats.isEmpty && !data.loaded)
          const LoadingList(side: 0)
        else if (chats.isEmpty)
          const Center(
            child: EdrakEmptyState(
              Texts.nothingToReport,
              icon: EdrakIcons.chat,
            ),
          )
        else ...[
          const _Question(Texts.whichChat),
          for (final chat in chats)
            if (data.personOf(chat) case final person?)
              PersonRow(
                person,
                side: 0,
                onTap: () async {
                  final saved = await context.push<bool>(
                    Routes.missedScam(chat.id),
                  );
                  if ((saved ?? false) && context.mounted) context.pop();
                },
              ),
        ],
      ],
    );
  }
}

/// What the other person sent, the newest first. More than these nobody looks through.
List<ChatLine> reportable(Chat chat) => [
  for (final line in chat.lines.reversed)
    if (!line.mine && line.eventId != null) line,
].take(20).toList();

/// Which message was the scam that EDRAK did not warn about.
class MissedScamPage extends ConsumerStatefulWidget {
  const MissedScamPage(this.chatId, {this.eventId, super.key});

  final String chatId;

  /// Chosen already, from the menu of a message.
  final String? eventId;

  @override
  ConsumerState<MissedScamPage> createState() => _MissedScamPageState();
}

class _MissedScamPageState extends ConsumerState<MissedScamPage> {
  final _clientId = const Uuid().v4();
  late String? _event = widget.eventId;
  bool _busy = false;
  bool _saved = false;
  String? _problem;

  Future<void> _send(String eventId) async {
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      await ref
          .read(storeProvider.notifier)
          .reportMissedScam(widget.chatId, eventId, clientId: _clientId);
      if (mounted) setState(() => _saved = true);
    } on Exception catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _problem = problemText(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_saved) return const ReportSaved(Texts.reportScam);
    final chat = ref.watch(
      storeProvider.select((data) => data.chats[widget.chatId]),
    );
    final all = chat == null ? const <ChatLine>[] : reportable(chat);
    final chosen = widget.eventId;
    final lines = chosen == null
        ? all
        // An old message is not among the newest.
        : chat?.lines.where((line) => line.eventId == chosen).toList() ??
              const <ChatLine>[];
    final event = _event;
    return FormPage(
      title: Texts.reportScam,
      note: _problem,
      onBack: context.pop,
      buttons: [
        if (lines.isNotEmpty)
          EdrakPillButton(
            Texts.send,
            waiting: _busy,
            onTap: event == null ? null : () => _send(event),
          ),
      ],
      children: [
        if (lines.isEmpty)
          const Center(
            child: EdrakEmptyState(
              Texts.nothingToReport,
              icon: EdrakIcons.chat,
            ),
          )
        else if (chosen == null)
          const _Question(Texts.whichMessage),
        for (final line in lines)
          EdrakCheckRow(
            _wordsOf(context, line),
            maxLines: 3,
            checked: line.eventId == event,
            // From the menu of a message there is nothing to choose.
            onChanged: _busy || chosen != null
                ? null
                : (_) => setState(() => _event = line.eventId),
          ),
      ],
    );
  }

  static String _wordsOf(BuildContext context, ChatLine line) {
    final what = switch (line.note) {
      final note? =>
        '${Texts.voiceNote(marked: false)}, ${lengthOf(note.durationS)}',
      null => line.text!.replaceAll(RegExp(r'\s+'), ' '),
    };
    return '${clockTime(context, line.at)}  $what';
  }
}

class _Question extends StatelessWidget {
  const _Question(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: EdrakSpace.s8),
    child: Text(
      text,
      style: EdrakType.body400.copyWith(color: EdrakColours.ink2),
    ),
  );
}
