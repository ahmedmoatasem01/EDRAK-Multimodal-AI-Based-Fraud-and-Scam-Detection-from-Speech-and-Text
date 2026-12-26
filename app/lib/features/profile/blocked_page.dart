import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:edrak/data/local/store.dart';
import 'package:edrak/data/local/store_data.dart';
import 'package:edrak/data/models/rest.dart';
import 'package:edrak/design/tokens.dart';
import 'package:edrak/design/typography.dart';
import 'package:edrak/design/widgets/press.dart';
import 'package:edrak/features/contacts/person_row.dart';
import 'package:edrak/features/join/signed_in.dart';
import 'package:edrak/features/shell/form_page.dart';
import 'package:edrak/features/shell/loading.dart';
import 'package:edrak/router.dart';
import 'package:edrak/texts.dart';

/// Everybody I blocked, also people who are not saved.
class BlockedPage extends ConsumerStatefulWidget {
  const BlockedPage({super.key});

  @override
  ConsumerState<BlockedPage> createState() => _BlockedPageState();
}

class _BlockedPageState extends ConsumerState<BlockedPage> {
  String? _note;

  Future<void> _unblock(Contact person) async {
    setState(() => _note = null);
    try {
      await ref.read(storeProvider.notifier).unblock(person.accountId);
    } on Exception catch (error) {
      if (mounted) setState(() => _note = problemText(error));
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(storeProvider);
    final blocked = [
      for (final person in data.people.values)
        if (person.blocked && !data.gone.contains(person.accountId)) person,
    ]..sort((a, b) => a.name.compareTo(b.name));
    return FormPage(
      title: Texts.blockedPeople,
      note: _note,
      onBack: () => context.pop(),
      buttons: const [],
      children: [
        if (!data.loaded)
          const LoadingList(side: 0)
        else if (blocked.isEmpty)
          Text(
            Texts.nobodyBlocked,
            style: EdrakType.body400.copyWith(color: EdrakColours.ink2),
          ),
        for (final person in blocked)
          PersonRow(
            person,
            key: ValueKey(person.accountId),
            side: 0,
            onTap: () => context.push(Routes.person(person.accountId)).ignore(),
            end: EdrakPress(
              onTap: () => _unblock(person),
              child: const Text(Texts.unblock, style: EdrakType.buttonSmall500),
            ),
          ),
      ],
    );
  }
}
