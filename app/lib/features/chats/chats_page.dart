import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:edrak/data/backend_provider.dart';
import 'package:edrak/data/local/search.dart';
import 'package:edrak/data/local/store.dart';
import 'package:edrak/data/local/store_data.dart';
import 'package:edrak/data/models/rest.dart';
import 'package:edrak/design/icons.dart';
import 'package:edrak/design/widgets/empty_state.dart';
import 'package:edrak/features/chats/chat_row.dart';
import 'package:edrak/features/shell/list_head.dart';
import 'package:edrak/features/shell/loading.dart';
import 'package:edrak/features/shell/offline_line.dart';
import 'package:edrak/features/shell/shell_page.dart';
import 'package:edrak/router.dart';
import 'package:edrak/texts.dart';

enum ChatFilter { all, unread, flagged }

/// The chats that fit, the newest first, each with the message to show.
List<(Chat, Contact, ChatLine)> chatsToShow(
  StoreData data, {
  ChatFilter filter = ChatFilter.all,
  String search = '',
}) {
  final wanted = forSearch(search);
  final found = <(Chat, Contact, ChatLine)>[];
  for (final chat in data.chats.values) {
    final person = data.personOf(chat);
    final last = chat.last;
    if (person == null || last == null) continue;
    final fits = switch (filter) {
      ChatFilter.all => true,
      ChatFilter.unread => chat.unread > 0,
      ChatFilter.flagged => chat.warned,
    };
    if (!fits) continue;
    if (wanted.isEmpty || forSearch(person.name).contains(wanted)) {
      found.add((chat, person, last));
      continue;
    }
    for (final line in chat.lines.reversed) {
      if (line.text != null && forSearch(line.text!).contains(wanted)) {
        found.add((chat, person, line));
        break;
      }
    }
  }
  return found..sort((a, b) => b.$1.last!.at.compareTo(a.$1.last!.at));
}

class ChatsPage extends ConsumerStatefulWidget {
  const ChatsPage({super.key});

  @override
  ConsumerState<ChatsPage> createState() => _ChatsPageState();
}

class _ChatsPageState extends ConsumerState<ChatsPage> {
  final _search = TextEditingController();
  var _filter = ChatFilter.all;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(storeProvider);
    final now = ref.watch(clockProvider)();
    final chats = chatsToShow(data, filter: _filter, search: _search.text);
    final all = _filter == ChatFilter.all && _search.text.trim().isEmpty;
    return ShellPage(
      title: Texts.chats,
      slivers: [
        SliverToBoxAdapter(
          child: ListHead(
            search: _search,
            onSearch: (_) => setState(() {}),
            filters: const {
              ChatFilter.all: Texts.all,
              ChatFilter.unread: Texts.unread,
              ChatFilter.flagged: Texts.flagged,
            },
            filter: _filter,
            onFilter: (filter) => setState(() => _filter = filter),
          ),
        ),
        if (data.loaded && !data.online)
          const SliverToBoxAdapter(child: OfflineLine()),
        if (chats.isEmpty && !data.loaded)
          const SliverToBoxAdapter(child: LoadingList())
        else if (chats.isEmpty)
          SliverToBoxAdapter(
            child: EdrakEmptyState(
              all ? Texts.noChats : Texts.nothingFound,
              icon: all ? EdrakIcons.chat : EdrakIcons.search,
            ),
          )
        else
          SliverList.builder(
            itemCount: chats.length,
            itemBuilder: (context, index) {
              final (chat, person, line) = chats[index];
              return ChatRow(
                key: ValueKey(chat.id),
                chat: chat,
                person: person,
                line: line,
                now: now,
                onTap: () => context.push(Routes.chat(chat.id)),
              );
            },
          ),
      ],
    );
  }
}
