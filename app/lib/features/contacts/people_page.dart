import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:edrak/data/local/search.dart';
import 'package:edrak/data/local/store.dart';
import 'package:edrak/data/local/store_data.dart';
import 'package:edrak/data/models/rest.dart';
import 'package:edrak/design/icons.dart';
import 'package:edrak/design/tokens.dart';
import 'package:edrak/design/widgets/empty_state.dart';
import 'package:edrak/design/widgets/pill_button.dart';
import 'package:edrak/design/widgets/search_field.dart';
import 'package:edrak/design/widgets/snackbar.dart';
import 'package:edrak/features/contacts/person_row.dart';
import 'package:edrak/features/join/signed_in.dart';
import 'package:edrak/features/shell/edges.dart';
import 'package:edrak/features/shell/loading.dart';
import 'package:edrak/features/shell/form_page.dart';
import 'package:edrak/router.dart';
import 'package:edrak/texts.dart';

/// My saved people by name. Somebody blocked cannot be called.
List<Contact> peopleToShow(
  StoreData data, {
  bool forCall = false,
  String search = '',
}) {
  final wanted = forSearch(search);
  return [
    for (final person in data.people.values)
      if (person.saved &&
          !data.gone.contains(person.accountId) &&
          !(forCall && person.blocked) &&
          forSearch(person.name).contains(wanted))
        person,
  ]..sort((a, b) => forSearch(a.name).compareTo(forSearch(b.name)));
}

/// Opens the chat, or starts the call, in the place of the page that asked.
Future<void> goToPerson(
  BuildContext context,
  WidgetRef ref,
  Contact person, {
  required bool forCall,
}) async {
  final store = ref.read(storeProvider.notifier);
  final chat = await store.chatWith(person);
  if (!context.mounted) return;
  if (forCall) {
    // Back to the lists. The page of the call opens by itself.
    context.go(Routes.calls);
    store.startCall(chat);
  } else {
    context
      ..go(Routes.chats)
      ..push(Routes.chat(chat)).ignore();
  }
}

/// "New chat" and "New call": my contacts, and the way to somebody new.
class PeoplePage extends ConsumerStatefulWidget {
  const PeoplePage({this.forCall = false, super.key});

  final bool forCall;

  @override
  ConsumerState<PeoplePage> createState() => _PeoplePageState();
}

class _PeoplePageState extends ConsumerState<PeoplePage> {
  final _search = TextEditingController();

  /// Whose chat is being opened.
  Contact? _going;
  String? _problem;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _go(Contact person) async {
    if (_going != null) return;
    setState(() => _going = person);
    try {
      await goToPerson(context, ref, person, forCall: widget.forCall);
    } on Exception catch (error) {
      if (mounted) setState(() => _problem = problemText(error));
    } finally {
      if (mounted) setState(() => _going = null);
    }
  }

  /// An address in the search field is taken along.
  void _add() {
    final text = _search.text.trim();
    context
        .push(
          widget.forCall ? '${Routes.addPerson}?call' : Routes.addPerson,
          extra: text.contains('@') ? text : null,
        )
        .ignore();
  }

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(storeProvider);
    final people = peopleToShow(
      data,
      forCall: widget.forCall,
      search: _search.text,
    );
    final all = _search.text.trim().isEmpty;
    return Scaffold(
      backgroundColor: EdrakColours.ground,
      body: Column(
        children: [
          Expanded(
            child: CustomScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              slivers: [
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    EdrakSpace.screenSide,
                    topEdge(context) + 1,
                    EdrakSpace.screenSide,
                    EdrakSpace.s12,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        PageHead(
                          widget.forCall ? Texts.newCall : Texts.newChat,
                          onBack: () => context.pop(),
                        ),
                        const SizedBox(height: EdrakSpace.s16),
                        EdrakSearchField(
                          controller: _search,
                          onChanged: (_) => setState(() {}),
                        ),
                        const SizedBox(height: EdrakSpace.s12),
                        EdrakPillButton(
                          Texts.addByEmail,
                          small: true,
                          kind: EdrakPillKind.secondary,
                          onTap: _add,
                        ),
                      ],
                    ),
                  ),
                ),
                if (people.isEmpty && !data.loaded)
                  const SliverToBoxAdapter(child: LoadingList())
                else if (people.isEmpty)
                  SliverToBoxAdapter(
                    child: EdrakEmptyState(
                      all ? Texts.noContacts : Texts.nothingFound,
                      icon: all ? EdrakIcons.chat : EdrakIcons.search,
                    ),
                  )
                else
                  SliverList.builder(
                    itemCount: people.length,
                    itemBuilder: (context, index) {
                      final person = people[index];
                      return PersonRow(
                        person,
                        key: ValueKey(person.accountId),
                        label: widget.forCall
                            ? Texts.callPerson(person.name)
                            : null,
                        note: person.blocked
                            ? Texts.youBlocked(person.name)
                            : null,
                        onTap: () => _go(person),
                        end: person.accountId == _going?.accountId
                            ? const RowWaits()
                            : null,
                      );
                    },
                  ),
                SliverToBoxAdapter(
                  child: SizedBox(height: bottomEdge(context, 28)),
                ),
              ],
            ),
          ),
          if (_problem case final problem?)
            Padding(
              padding: EdgeInsets.fromLTRB(12, 0, 12, bottomEdge(context, 22)),
              child: EdrakSnackbar(
                problem,
                action: Texts.ok,
                onAction: () => setState(() => _problem = null),
              ),
            ),
        ],
      ),
    );
  }
}
