import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:edrak/data/local/store.dart';
import 'package:edrak/data/local/store_data.dart';
import 'package:edrak/data/models/rest.dart';
import 'package:edrak/data/repositories/backend.dart';
import 'package:edrak/design/icons.dart';
import 'package:edrak/design/tokens.dart';
import 'package:edrak/design/typography.dart';
import 'package:edrak/design/widgets/avatar.dart';
import 'package:edrak/design/widgets/pill_button.dart';
import 'package:edrak/design/widgets/search_field.dart';
import 'package:edrak/features/contacts/people_page.dart';
import 'package:edrak/features/join/signed_in.dart';
import 'package:edrak/features/shell/form_page.dart';
import 'package:edrak/features/shell/loading.dart';
import 'package:edrak/router.dart';
import 'package:edrak/texts.dart';

/// One person: who they are, my name for them, and what I can do.
class PersonPage extends ConsumerStatefulWidget {
  const PersonPage(this.accountId, {super.key});

  final String accountId;

  @override
  ConsumerState<PersonPage> createState() => _PersonPageState();
}

class _PersonPageState extends ConsumerState<PersonPage> {
  late final TextEditingController _name;
  late final Store _store = ref.read(storeProvider.notifier);

  /// The text of the button whose request runs.
  String? _busy;
  String? _note;

  @override
  void initState() {
    super.initState();
    final person = ref.read(storeProvider).people[widget.accountId];
    _name = TextEditingController(text: person?.savedName);
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _ask(String button, Future<void> Function() request) async {
    if (_busy != null) return;
    setState(() {
      _busy = button;
      _note = null;
    });
    try {
      await request();
    } on Exception catch (error) {
      if (error is! OfflineException && error is! BackendException) rethrow;
      if (mounted) setState(() => _note = problemText(error));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _save(Contact person) => _ask(Texts.save, () async {
    FocusScope.of(context).unfocus();
    await _store.savePerson(person, _name.text.trim());
  });

  Future<void> _remove(Contact person) => _ask(Texts.removeContact, () async {
    await _store.removePerson(person.accountId);
    _name.clear();
  });

  Future<void> _go(Contact person, {required bool forCall}) => _ask(
    forCall ? Texts.call : Texts.message,
    () => goToPerson(context, ref, person, forCall: forCall),
  );

  Future<void> _block(Contact person) => _ask(Texts.block, () async {
    final done = person.blocked
        ? await _store.unblock(person.accountId)
        : await _store.block(person.accountId);
    if (!done) throw const OfflineException();
  });

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(storeProvider);
    final person = data.people[widget.accountId];
    final gone = data.gone.contains(widget.accountId);
    void back() => context.canPop() ? context.pop() : context.go(Routes.chats);
    if (person == null) {
      // The people have not come yet, or it is nobody.
      return FormPage(
        title: '',
        onBack: back,
        buttons: const [],
        children: [
          if (data.loaded)
            const Text(Texts.wentWrong, style: EdrakType.body400)
          else
            const LoadingList(side: 0, count: 1),
        ],
      );
    }
    return FormPage(
      title: person.name,
      seal: person.verifiedBusiness,
      note: _note,
      onBack: back,
      buttons: [
        if (!gone) ...[
          EdrakPillButton(
            person.blocked ? Texts.unblock : Texts.block,
            small: true,
            kind: EdrakPillKind.secondary,
            waiting: _busy == Texts.block,
            onTap: _busy != null ? null : () => _block(person),
          ),
          EdrakPillButton(
            Texts.report(person.name),
            small: true,
            icon: EdrakIcons.flag,
            kind: EdrakPillKind.secondary,
            onTap: () => context.push(Routes.report(person.accountId)).ignore(),
          ),
        ],
      ],
      children: [
        _Who(person, gone: gone),
        const SizedBox(height: EdrakSpace.s16),
        if (gone)
          Text(
            Texts.accountDeleted,
            style: EdrakType.body400.copyWith(color: EdrakColours.ink2),
          )
        else ...[
          _Actions(
            busy: _busy,
            onMessage: _busy != null ? null : () => _go(person, forCall: false),
            onCall: _busy != null || person.blocked
                ? null
                : () => _go(person, forCall: true),
          ),
          if (person.officialDomains.isNotEmpty) ...[
            const SizedBox(height: EdrakSpace.s20),
            _Sites(person.officialDomains),
          ],
          const SizedBox(height: EdrakSpace.s20),
          ..._saving(person),
        ],
      ],
    );
  }

  List<Widget> _saving(Contact person) {
    final wanted = _name.text.trim();
    final isNew = wanted.isNotEmpty && wanted != person.savedName;
    return [
      Text(
        Texts.saveAs,
        style: EdrakType.note400.copyWith(color: EdrakColours.ink2),
      ),
      const SizedBox(height: EdrakSpace.s6),
      EdrakFieldBox(
        child: Semantics(
          label: Texts.saveAs,
          child: EdrakTextInput(
            hint: '',
            style: EdrakType.body400,
            controller: _name,
            maxLength: 80,
            action: TextInputAction.done,
            onChanged: (_) => setState(() => _note = null),
            onSubmitted: (_) {
              if (isNew) unawaited(_save(person));
            },
          ),
        ),
      ),
      const SizedBox(height: EdrakSpace.s12),
      if (isNew || !person.saved)
        EdrakPillButton(
          Texts.save,
          small: true,
          waiting: _busy == Texts.save,
          onTap: isNew && _busy == null ? () => _save(person) : null,
        )
      else
        EdrakPillButton(
          Texts.removeContact,
          small: true,
          kind: EdrakPillKind.secondary,
          waiting: _busy == Texts.removeContact,
          onTap: _busy != null ? null : () => _remove(person),
        ),
    ];
  }
}

/// The picture, and what EDRAK knows for sure about the person.
class _Who extends StatelessWidget {
  const _Who(this.person, {required this.gone});

  final Contact person;
  final bool gone;

  @override
  Widget build(BuildContext context) {
    final lines = [
      if (person.verifiedBusiness) Texts.verifiedBusiness,
      if (person.blocked) Texts.youBlocked(person.name),
      if (!person.saved) Texts.notInContacts,
      // A person can take any name, also that of a bank.
      if (person.saved && person.savedName != person.displayName)
        Texts.ownName(shownName(person.displayName)),
    ];
    return Row(
      children: [
        EdrakAvatar(
          person.name,
          size: 72,
          saved: person.saved,
          tone: person.tone,
        ),
        const SizedBox(width: EdrakSpace.s16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final line in lines)
                Text(
                  line,
                  style: EdrakType.body400.copyWith(
                    color: line == Texts.notInContacts
                        ? EdrakColours.cautionText
                        : EdrakColours.ink2,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Actions extends StatelessWidget {
  const _Actions({
    required this.busy,
    required this.onMessage,
    required this.onCall,
  });

  final String? busy;
  final VoidCallback? onMessage;
  final VoidCallback? onCall;

  @override
  Widget build(BuildContext context) {
    final buttons = [
      EdrakPillButton(
        Texts.message,
        small: true,
        icon: EdrakIcons.chat,
        kind: EdrakPillKind.secondary,
        waiting: busy == Texts.message,
        onTap: onMessage,
      ),
      EdrakPillButton(
        Texts.call,
        small: true,
        icon: EdrakIcons.phone,
        kind: EdrakPillKind.secondary,
        waiting: busy == Texts.call,
        onTap: onCall,
      ),
    ];
    // Side by side, and under each other with large text.
    if (MediaQuery.textScalerOf(context).scale(16) > 24) {
      return Column(
        children: [
          buttons.first,
          const SizedBox(height: EdrakSpace.s12),
          buttons.last,
        ],
      );
    }
    return Row(
      children: [
        Expanded(child: buttons.first),
        const SizedBox(width: EdrakSpace.s12),
        Expanded(child: buttons.last),
      ],
    );
  }
}

/// The names of the sites as text. Nothing here opens a page.
class _Sites extends StatelessWidget {
  const _Sites(this.domains);

  final List<String> domains;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        Texts.officialSites,
        style: EdrakType.note400.copyWith(color: EdrakColours.ink2),
      ),
      for (final domain in domains)
        Padding(
          padding: const EdgeInsets.only(top: EdrakSpace.s4),
          child: Text(
            domain,
            textDirection: TextDirection.ltr,
            style: EdrakType.body400,
          ),
        ),
    ],
  );
}
