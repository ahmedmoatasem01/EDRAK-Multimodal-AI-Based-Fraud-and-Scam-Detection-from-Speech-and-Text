import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:edrak/data/backend_provider.dart';
import 'package:edrak/data/local/search.dart';
import 'package:edrak/data/local/store.dart';
import 'package:edrak/data/local/store_data.dart';
import 'package:edrak/data/models/rest.dart';
import 'package:edrak/data/models/server_message.dart';
import 'package:edrak/design/icons.dart';
import 'package:edrak/design/widgets/empty_state.dart';
import 'package:edrak/features/calls/call_row.dart';
import 'package:edrak/features/shell/list_head.dart';
import 'package:edrak/features/shell/loading.dart';
import 'package:edrak/features/shell/offline_line.dart';
import 'package:edrak/features/shell/shell_page.dart';
import 'package:edrak/texts.dart';

enum CallFilter { all, missed, flagged }

/// The calls that fit, the newest first.
List<(CallItem, Contact)> callsToShow(
  StoreData data, {
  CallFilter filter = CallFilter.all,
  String search = '',
}) {
  final wanted = forSearch(search);
  return [
    for (final call in data.calls)
      if (data.personOf(
            data.chats[call.conversationId] ?? Chat(call.conversationId),
          )
          case final person?
          when switch (filter) {
                CallFilter.all => true,
                CallFilter.missed => call.missedBy(data.me),
                CallFilter.flagged => call.warned,
              } &&
              forSearch(person.name).contains(wanted))
        (call, person),
  ];
}

class CallsPage extends ConsumerStatefulWidget {
  const CallsPage({super.key});

  @override
  ConsumerState<CallsPage> createState() => _CallsPageState();
}

class _CallsPageState extends ConsumerState<CallsPage> {
  final _search = TextEditingController();
  var _filter = CallFilter.all;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(storeProvider);
    final now = ref.watch(clockProvider)();
    final calls = callsToShow(data, filter: _filter, search: _search.text);
    final all = _filter == CallFilter.all && _search.text.trim().isEmpty;
    return ShellPage(
      title: Texts.calls,
      slivers: [
        SliverToBoxAdapter(
          child: ListHead(
            search: _search,
            onSearch: (_) => setState(() {}),
            filters: const {
              CallFilter.all: Texts.all,
              CallFilter.missed: Texts.missed,
              CallFilter.flagged: Texts.flagged,
            },
            filter: _filter,
            onFilter: (filter) => setState(() => _filter = filter),
          ),
        ),
        if (data.loaded && !data.online)
          const SliverToBoxAdapter(child: OfflineLine()),
        if (calls.isEmpty && !data.loaded)
          const SliverToBoxAdapter(child: LoadingList())
        else if (calls.isEmpty)
          SliverToBoxAdapter(
            child: EdrakEmptyState(
              all ? Texts.noCalls : Texts.nothingFound,
              icon: all ? EdrakIcons.phone : EdrakIcons.search,
            ),
          )
        else
          SliverList.builder(
            itemCount: calls.length,
            itemBuilder: (context, index) {
              final (call, person) = calls[index];
              final canCall =
                  !person.blocked && !data.gone.contains(person.accountId);
              return CallRow(
                key: ValueKey(call.callId),
                call: call,
                person: person,
                me: data.me,
                now: now,
                onCall: canCall
                    ? () => ref
                          .read(storeProvider.notifier)
                          .startCall(call.conversationId)
                    : null,
              );
            },
          ),
      ],
    );
  }
}
