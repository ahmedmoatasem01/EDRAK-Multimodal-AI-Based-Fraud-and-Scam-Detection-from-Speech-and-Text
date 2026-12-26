import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:edrak/data/local/store.dart';
import 'package:edrak/data/local/store_data.dart';
import 'package:edrak/data/models/rest.dart';
import 'package:edrak/data/repositories/backend.dart';
import 'package:edrak/design/tokens.dart';
import 'package:edrak/design/typography.dart';
import 'package:edrak/design/widgets/avatar.dart';
import 'package:edrak/design/widgets/pill_button.dart';
import 'package:edrak/design/widgets/search_field.dart';
import 'package:edrak/features/chats/chat_row.dart';
import 'package:edrak/features/contacts/people_page.dart';
import 'package:edrak/features/join/signed_in.dart';
import 'package:edrak/features/shell/form_page.dart';
import 'package:edrak/texts.dart';

/// Finds a person by their exact email. The email is asked from the server and then forgotten.
class AddPersonPage extends ConsumerStatefulWidget {
  const AddPersonPage({this.forCall = false, this.email = '', super.key});

  final bool forCall;
  final String email;

  @override
  ConsumerState<AddPersonPage> createState() => _AddPersonPageState();
}

class _AddPersonPageState extends ConsumerState<AddPersonPage> {
  late final _email = TextEditingController(text: widget.email);
  final _name = TextEditingController();
  Contact? _found;

  /// The text of the button whose request runs.
  String? _busy;
  String? _note;

  @override
  void dispose() {
    _email.dispose();
    _name.dispose();
    super.dispose();
  }

  bool get _emailFits => looksLikeEmail(_email.text);
  String get _wantedName => _name.text.trim();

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
      if (!mounted) return;
      final unknown = error is BackendException && error.code == 'not_found';
      setState(() => _note = unknown ? Texts.noAccount : problemText(error));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _find() => _ask(Texts.find, () async {
    final person = await ref
        .read(storeProvider.notifier)
        .findPerson(_email.text.trim());
    if (mounted) setState(() => _found = person);
  });

  Future<void> _save() => _ask(Texts.save, () async {
    final saved = await ref
        .read(storeProvider.notifier)
        .savePerson(_found!, _wantedName);
    if (mounted) setState(() => _found = saved);
  });

  Future<void> _go() => _ask(
    _goText,
    () => goToPerson(context, ref, _found!, forCall: widget.forCall),
  );

  String get _goText => widget.forCall ? Texts.call : Texts.message;

  void _back() {
    if (_found == null) {
      context.pop();
    } else {
      setState(() {
        _found = _note = null;
        _name.clear();
      });
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _found == null,
    onPopInvokedWithResult: (popped, _) {
      if (!popped) _back();
    },
    child: _found == null ? _emailPage() : _personPage(_found!),
  );

  Widget _emailPage() => FormPage(
    key: const ValueKey('email'),
    title: Texts.theirEmail,
    note: _note,
    onBack: _back,
    buttons: [
      EdrakPillButton(
        Texts.find,
        height: 54,
        waiting: _busy == Texts.find,
        onTap: _emailFits ? _find : null,
      ),
    ],
    children: [
      EdrakFieldBox(
        child: Semantics(
          label: Texts.theirEmail,
          child: EdrakTextInput(
            hint: '',
            style: EdrakType.body400,
            controller: _email,
            keyboard: TextInputType.emailAddress,
            maxLength: 254,
            focused: true,
            action: TextInputAction.search,
            onChanged: (_) => setState(() => _note = null),
            onSubmitted: (_) {
              if (_emailFits) _find();
            },
          ),
        ),
      ),
    ],
  );

  Widget _personPage(Contact person) {
    final canGo = _busy == null && !(widget.forCall && person.blocked);
    return FormPage(
      key: const ValueKey('person'),
      title: Texts.addByEmail,
      note: _note,
      onBack: _back,
      buttons: [
        if (!person.saved)
          EdrakPillButton(
            Texts.save,
            height: 54,
            waiting: _busy == Texts.save,
            onTap: _wantedName.isEmpty || _busy != null ? null : _save,
          ),
        EdrakPillButton(
          _goText,
          height: 54,
          kind: person.saved ? EdrakPillKind.primary : EdrakPillKind.secondary,
          waiting: _busy == _goText,
          onTap: canGo ? _go : null,
        ),
      ],
      children: [
        Row(
          children: [
            EdrakAvatar(person.name, saved: person.saved, tone: person.tone),
            const SizedBox(width: EdrakSpace.s14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  PersonName(person, style: EdrakType.body500),
                  if (person.blocked || !person.saved) ...[
                    const SizedBox(height: 3),
                    Text(
                      person.blocked
                          ? Texts.youBlocked(person.name)
                          : Texts.notInContacts,
                      style: EdrakType.note400.copyWith(
                        color: EdrakColours.ink2,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
        if (!person.saved) ...[
          const SizedBox(height: EdrakSpace.s20),
          EdrakFieldBox(
            child: Semantics(
              label: Texts.saveAs,
              child: EdrakTextInput(
                // Empty on purpose: the name above was chosen by that person, and a saved name is one I trust.
                hint: Texts.saveAs,
                style: EdrakType.body400,
                controller: _name,
                maxLength: 80,
                action: TextInputAction.done,
                onChanged: (_) => setState(() => _note = null),
                onSubmitted: (_) {
                  if (_wantedName.isNotEmpty) _save();
                },
              ),
            ),
          ),
        ],
      ],
    );
  }
}
