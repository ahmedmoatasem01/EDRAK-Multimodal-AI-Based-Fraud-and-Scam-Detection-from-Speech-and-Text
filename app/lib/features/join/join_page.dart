import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:edrak/data/backend_provider.dart';
import 'package:edrak/data/local/store.dart';
import 'package:edrak/data/repositories/backend.dart';
import 'package:edrak/design/tokens.dart';
import 'package:edrak/design/typography.dart';
import 'package:edrak/design/widgets/check_row.dart';
import 'package:edrak/design/widgets/pill_button.dart';
import 'package:edrak/design/widgets/search_field.dart';
import 'package:edrak/features/shell/form_page.dart';
import 'package:edrak/features/join/privacy_text.dart';
import 'package:edrak/features/join/signed_in.dart';
import 'package:edrak/router.dart';
import 'package:edrak/texts.dart';

enum _Step { consent, needed, name }

/// What a new account needs before the chats: the age, the consent and a name.
class JoinPage extends ConsumerStatefulWidget {
  const JoinPage({this.agreed = false, super.key});

  /// Only the name is missing.
  final bool agreed;

  @override
  ConsumerState<JoinPage> createState() => _JoinPageState();
}

class _JoinPageState extends ConsumerState<JoinPage> {
  final _name = TextEditingController();
  late var _step = widget.agreed ? _Step.name : _Step.consent;
  bool _adult = false;
  bool _mayCheck = false;
  bool _busy = false;
  String? _note;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _show(_Step step) => setState(() {
    _step = step;
    _note = null;
  });

  Future<void> _ask(Future<void> Function() request) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _note = null;
    });
    try {
      await request();
    } on Exception catch (error) {
      if (error is! OfflineException && error is! BackendException) rethrow;
      if (mounted) setState(() => _note = problemText(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _agree() => _ask(() async {
    await ref.read(storeProvider.notifier).agree(consentVersion);
    if (!mounted) return;
    // Google may have given one already.
    _name.text = ref.read(storeProvider).me?.displayName ?? '';
    _show(_Step.name);
  });

  Future<void> _saveName() => _ask(() async {
    await ref.read(storeProvider.notifier).changeName(_name.text.trim());
    if (!mounted) return;
    final next = await pageAfterJoining(ref);
    if (mounted) context.go(next);
  });

  /// Leaving works without a connection too: this phone forgets the account in any case.
  Future<void> _leave() async {
    unawaited(
      ref
          .read(backendProvider)
          .signOut()
          .then<void>((_) {}, onError: (Object _) {}),
    );
    context.go(Routes.welcome);
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (_, _) {
      switch (_step) {
        case _Step.consent:
          _show(_Step.needed);
        case _Step.needed:
          _show(_Step.consent);
        case _Step.name:
          break;
      }
    },
    child: switch (_step) {
      _Step.consent => _consentPage(),
      _Step.needed => _neededPage(),
      _Step.name => _namePage(),
    },
  );

  Widget _consentPage() => FormPage(
    key: const ValueKey(_Step.consent),
    title: Texts.beforeYouStart,
    note: _note,
    buttons: [
      EdrakPillButton(
        Texts.agree,
        height: 54,
        waiting: _busy,
        onTap: _adult && _mayCheck ? _agree : null,
      ),
      EdrakPillButton(
        Texts.notNow,
        height: 54,
        kind: EdrakPillKind.secondary,
        onTap: _busy ? null : () => _show(_Step.needed),
      ),
    ],
    children: [
      const PrivacyText(),
      const SizedBox(height: EdrakSpace.s16),
      EdrakCheckRow(
        Texts.adult,
        checked: _adult,
        onChanged: (on) => setState(() => _adult = on),
      ),
      EdrakCheckRow(
        Texts.mayCheck,
        checked: _mayCheck,
        onChanged: (on) => setState(() => _mayCheck = on),
      ),
    ],
  );

  Widget _neededPage() => FormPage(
    key: const ValueKey(_Step.needed),
    title: Texts.needsOk,
    buttons: [
      EdrakPillButton(
        Texts.back,
        height: 54,
        onTap: () => _show(_Step.consent),
      ),
      EdrakPillButton(
        Texts.leave,
        height: 54,
        kind: EdrakPillKind.secondary,
        onTap: _leave,
      ),
    ],
    children: [
      Text(
        Texts.needsOkWhy,
        style: EdrakType.body400.copyWith(color: EdrakColours.ink2),
      ),
    ],
  );

  Widget _namePage() {
    final fits = _name.text.trim().isNotEmpty;
    return FormPage(
      key: const ValueKey(_Step.name),
      title: Texts.yourName,
      note: _note,
      buttons: [
        EdrakPillButton(
          Texts.continueOn,
          height: 54,
          waiting: _busy,
          onTap: fits ? _saveName : null,
        ),
      ],
      children: [
        EdrakFieldBox(
          child: Semantics(
            label: Texts.yourName,
            child: EdrakTextInput(
              hint: '',
              style: EdrakType.body400,
              controller: _name,
              autofill: AutofillHints.name,
              maxLength: 80,
              focused: true,
              action: TextInputAction.done,
              onChanged: (_) => setState(() => _note = null),
              onSubmitted: (_) {
                if (fits) unawaited(_saveName());
              },
            ),
          ),
        ),
        const SizedBox(height: EdrakSpace.s10),
        Text(
          Texts.nameSeen,
          style: EdrakType.note400.copyWith(color: EdrakColours.ink2),
        ),
      ],
    );
  }
}
