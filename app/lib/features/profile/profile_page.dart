import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:edrak/data/backend_provider.dart';
import 'package:edrak/data/local/on_phone.dart';
import 'package:edrak/data/local/store.dart';
import 'package:edrak/data/models/values.dart';
import 'package:edrak/data/repositories/backend.dart';
import 'package:edrak/design/tokens.dart';
import 'package:edrak/design/typography.dart';
import 'package:edrak/design/widgets/pill_button.dart';
import 'package:edrak/design/widgets/search_field.dart';
import 'package:edrak/design/widgets/sheet.dart';
import 'package:edrak/features/help/bank_number.dart';
import 'package:edrak/features/join/signed_in.dart';
import 'package:edrak/features/profile/leave_account.dart';
import 'package:edrak/features/profile/menu_row.dart';
import 'package:edrak/features/shell/form_page.dart';
import 'package:edrak/router.dart';
import 'package:edrak/texts.dart';

/// "Your profile": my name, the number of my bank, and the way to everything about my account.
class ProfilePage extends ConsumerStatefulWidget {
  const ProfilePage({super.key});

  @override
  ConsumerState<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends ConsumerState<ProfilePage> {
  final _name = TextEditingController();
  final _bank = TextEditingController();
  late final OnPhone _phone = ref.read(onPhoneProvider);
  String _savedBank = '';

  /// What of this page is being asked.
  String? _busy;
  String? _note;

  @override
  void initState() {
    super.initState();
    _name.text = ref.read(storeProvider).me?.displayName ?? '';
    unawaited(_readBank());
  }

  @override
  void dispose() {
    _name.dispose();
    _bank.dispose();
    super.dispose();
  }

  Future<void> _readBank() async {
    final number = await _phone.read(bankNumberKey) ?? '';
    if (!mounted) return;
    setState(() {
      _savedBank = number;
      if (_bank.text.isEmpty) _bank.text = number;
    });
  }

  Future<void> _ask(String what, Future<void> Function() request) async {
    if (_busy != null) return;
    setState(() {
      _busy = what;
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

  Future<void> _saveName() => _ask(Texts.yourName, () async {
    FocusScope.of(context).unfocus();
    await ref.read(storeProvider.notifier).changeName(_name.text.trim());
    if (mounted) _name.text = _name.text.trim();
  });

  /// An empty field takes the number away.
  Future<void> _saveBank() => _ask(Texts.bankNumber, () async {
    FocusScope.of(context).unfocus();
    final number = _bank.text.trim();
    await _phone.write(bankNumberKey, number.isEmpty ? null : number);
    if (mounted) setState(() => _savedBank = _bank.text = number);
  });

  Future<bool> _sure({
    required String title,
    required String what,
    required String yes,
  }) async =>
      await showEdrakSheet<bool>(
        context,
        builder: (context) => EdrakSheet(
          title: title,
          children: [
            Text(
              what,
              style: EdrakType.body400.copyWith(color: EdrakColours.ink2),
            ),
            const SizedBox(height: EdrakSpace.s20),
            EdrakPillButton(yes, onTap: () => Navigator.pop(context, true)),
            const SizedBox(height: EdrakSpace.s12),
            EdrakPillButton(
              Texts.cancel,
              kind: EdrakPillKind.secondary,
              onTap: () => Navigator.pop(context, false),
            ),
          ],
        ),
      ) ??
      false;

  /// Works without a connection too. Then the server ends the sign-in by itself after 30 days.
  Future<void> _signOut() async {
    final sure = await _sure(
      title: Texts.signOut,
      what: Texts.signOutWhat,
      yes: Texts.signOut,
    );
    if (!sure || !mounted) return;
    await _ask(Texts.signOut, () async {
      try {
        await ref.read(backendProvider).signOut();
      } on OfflineException {
        // See above.
      } on BackendException {
        // Signed out already.
      }
      if (mounted) await _forget(Routes.welcome);
    });
  }

  Future<void> _forget(String page) => forgetAccount(
    ProviderScope.containerOf(context, listen: false),
    GoRouter.of(context),
    page: page,
  );

  Future<void> _delete() async {
    final sure = await _sure(
      title: Texts.deleteAccount,
      what: Texts.deleteAccountWhat,
      yes: Texts.delete,
    );
    if (!sure || !mounted) return;
    await _ask(Texts.deleteAccount, () async {
      await ref.read(backendProvider).deleteAccount();
      if (mounted) await _forget(Routes.signedOut(SignedOutWhy.deleted));
    });
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(storeProvider.select((data) => data.me));
    // The name may come after the page.
    ref.listen(storeProvider.select((data) => data.me?.displayName), (_, name) {
      if (_name.text.isEmpty && name != null) _name.text = name;
    });
    final name = _name.text.trim();
    void open(String page) => context.push(page).ignore();
    return FormPage(
      title: Texts.yourProfile,
      note: _note,
      onBack: () => context.canPop() ? context.pop() : context.go(Routes.chats),
      buttons: const [],
      children: [
        _Field(
          Texts.yourName,
          _name,
          note: Texts.nameSeen,
          maxLength: 80,
          onChanged: () => setState(() => _note = null),
          waiting: _busy == Texts.yourName,
          onSave: name.isNotEmpty && name != me?.displayName ? _saveName : null,
        ),
        const SizedBox(height: EdrakSpace.s20),
        _Field(
          Texts.bankNumber,
          _bank,
          note: Texts.bankNumberStays,
          keyboard: TextInputType.phone,
          maxLength: 24,
          onChanged: () => setState(() => _note = null),
          waiting: _busy == Texts.bankNumber,
          onSave: _bank.text.trim() != _savedBank ? _saveBank : null,
        ),
        const SizedBox(height: EdrakSpace.s16),
        MenuRow(
          Texts.callsAndNotifications,
          onTap: () => open(Routes.permissions),
        ),
        MenuRow(Texts.blockedPeople, onTap: () => open(Routes.blocked)),
        MenuRow(Texts.privacyTitle, onTap: () => open(Routes.privacy)),
        MenuRow(Texts.about, onTap: () => open(Routes.about)),
        MenuRow(
          Texts.signOut,
          opensPage: false,
          waiting: _busy == Texts.signOut,
          onTap: _busy != null ? null : _signOut,
        ),
        MenuRow(
          Texts.deleteAccount,
          opensPage: false,
          waiting: _busy == Texts.deleteAccount,
          onTap: _busy != null ? null : _delete,
        ),
      ],
    );
  }
}

/// One thing to write. "Save" is there only while there is something to save.
class _Field extends StatelessWidget {
  const _Field(
    this.label,
    this.controller, {
    required this.note,
    required this.maxLength,
    required this.onChanged,
    required this.onSave,
    required this.waiting,
    this.keyboard,
  });

  final String label;
  final bool waiting;
  final TextEditingController controller;
  final String note;
  final int maxLength;
  final VoidCallback onChanged;
  final VoidCallback? onSave;
  final TextInputType? keyboard;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: EdrakType.note400.copyWith(color: EdrakColours.ink2)),
      const SizedBox(height: EdrakSpace.s6),
      EdrakFieldBox(
        child: Semantics(
          label: label,
          child: EdrakTextInput(
            hint: '',
            style: EdrakType.body400,
            controller: controller,
            keyboard: keyboard,
            maxLength: maxLength,
            action: TextInputAction.done,
            onChanged: (_) => onChanged(),
            onSubmitted: (_) => onSave?.call(),
          ),
        ),
      ),
      const SizedBox(height: EdrakSpace.s6),
      Text(note, style: EdrakType.note400.copyWith(color: EdrakColours.ink3)),
      if (onSave != null) ...[
        const SizedBox(height: EdrakSpace.s12),
        EdrakPillButton(
          Texts.save,
          small: true,
          waiting: waiting,
          onTap: onSave,
        ),
      ],
    ],
  );
}
