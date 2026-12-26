import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:edrak/data/backend_provider.dart';
import 'package:edrak/data/repositories/backend.dart';
import 'package:edrak/design/tokens.dart';
import 'package:edrak/design/typography.dart';
import 'package:edrak/design/widgets/pill_button.dart';
import 'package:edrak/design/widgets/search_field.dart';
import 'package:edrak/features/shell/form_page.dart';
import 'package:edrak/features/join/signed_in.dart';
import 'package:edrak/router.dart';
import 'package:edrak/texts.dart';

enum _Step { email, code, invite }

/// Email, code, and the invite of a new account. All of it stays in the memory of this page.
class SignInPage extends ConsumerStatefulWidget {
  const SignInPage({this.googleToken, super.key});

  /// The person came from Google, and only the invite is missing.
  final String? googleToken;

  @override
  ConsumerState<SignInPage> createState() => _SignInPageState();
}

class _SignInPageState extends ConsumerState<SignInPage> {
  /// Rule R1.
  static const _tries = 5;

  final _email = TextEditingController();
  final _code = TextEditingController();
  final _invite = TextEditingController();
  late var _step = widget.googleToken == null ? _Step.email : _Step.invite;
  int _wrong = 0;
  bool _busy = false;

  /// The code is being sent again.
  bool _again = false;
  String? _note;

  Backend get _backend => ref.read(backendProvider);
  String get _address => _email.text.trim();

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    _invite.dispose();
    super.dispose();
  }

  void _show(_Step step, {String? note}) => setState(() {
    _step = step;
    _note = note;
  });

  void _back() {
    switch (_step) {
      case _Step.invite when widget.googleToken == null:
      case _Step.code:
        _code.clear();
        _show(_Step.email);
      case _Step.invite:
      case _Step.email:
        context.canPop() ? context.pop() : context.go(Routes.welcome);
    }
  }

  /// One request at a time. [no] says what a refusal of the server means here, or null for the usual words.
  Future<void> _ask(
    Future<void> Function() request, {
    required bool Function(BackendException no) no,
    bool again = false,
  }) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _again = again;
      _note = null;
    });
    try {
      await request();
    } on Exception catch (error) {
      if (error is! OfflineException && error is! BackendException) rethrow;
      if (!mounted) return;
      if (error is BackendException && no(error)) return;
      setState(() => _note = problemText(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sendCode({bool again = false}) => _ask(
    () async {
      await _backend.startEmail(_address);
      if (!mounted) return;
      _wrong = 0;
      _code.clear();
      _show(_Step.code, note: again ? Texts.codeSent : null);
    },
    no: (_) => false,
    again: again,
  );

  Future<void> _signIn() => _ask(
    () async {
      final invite = _step == _Step.invite ? _invite.text.trim() : null;
      final isNew = switch (widget.googleToken) {
        final token? => await _backend.signInWithGoogle(
          idToken: token,
          invite: invite,
        ),
        null => await _backend.verifyEmail(
          email: _address,
          code: _code.text,
          invite: invite,
        ),
      };
      if (!mounted) return;
      final next = await pageAfterSignIn(ref, isNew: isNew);
      if (mounted) context.go(next);
    },
    no: (error) {
      switch (error.code) {
        case 'invite_needed':
          _show(_Step.invite);
        case 'invite_wrong':
          setState(() => _note = Texts.wrongInvite);
        case 'code_wrong':
          _code.clear();
          _wrong++;
          // The server counts too, and its "too many" comes with the time to wait.
          final left = _tries - _wrong;
          _show(
            _Step.code,
            note: left > 0 ? Texts.wrongCode(left) : Texts.oldCode,
          );
        case 'code_expired':
          _code.clear();
          _show(_Step.code, note: Texts.oldCode);
        default:
          final page = closedAccountPage(error);
          if (page == null) return false;
          context.go(page);
      }
      return true;
    },
  );

  @override
  Widget build(BuildContext context) => PopScope(
    canPop:
        _step == _Step.email ||
        _step == _Step.invite && widget.googleToken != null,
    onPopInvokedWithResult: (popped, _) {
      if (!popped) _back();
    },
    child: switch (_step) {
      _Step.email => _emailPage(),
      _Step.code => _codePage(),
      _Step.invite => _invitePage(),
    },
  );

  Widget _emailPage() => FormPage(
    key: const ValueKey(_Step.email),
    title: Texts.yourEmail,
    note: _note,
    onBack: _back,
    buttons: [
      EdrakPillButton(
        Texts.sendCode,
        height: 54,
        waiting: _busy,
        onTap: _emailFits ? _sendCode : null,
      ),
    ],
    children: [
      _field(
        _email,
        label: Texts.yourEmail,
        keyboard: TextInputType.emailAddress,
        autofill: AutofillHints.email,
        maxLength: 254,
        onDone: _emailFits ? _sendCode : null,
      ),
    ],
  );

  bool get _emailFits => looksLikeEmail(_address);

  Widget _codePage() => FormPage(
    key: const ValueKey(_Step.code),
    title: Texts.enterCode(_address),
    note: _note,
    onBack: _back,
    buttons: [
      EdrakPillButton(
        Texts.continueOn,
        height: 54,
        waiting: _busy && !_again,
        onTap: _codeFits && !_busy ? _signIn : null,
      ),
      EdrakPillButton(
        Texts.sendAgain,
        height: 54,
        kind: EdrakPillKind.secondary,
        waiting: _busy && _again,
        onTap: _busy ? null : () => _sendCode(again: true),
      ),
    ],
    children: [
      _field(
        _code,
        label: Texts.enterCode(_address),
        keyboard: TextInputType.number,
        autofill: AutofillHints.oneTimeCode,
        maxLength: 6,
        digits: true,
        onDone: _codeFits ? _signIn : null,
        // The last digit is enough.
        onChanged: (_) {
          if (_codeFits) unawaited(_signIn());
        },
      ),
    ],
  );

  bool get _codeFits => _code.text.length == 6;

  Widget _invitePage() => FormPage(
    key: const ValueKey(_Step.invite),
    title: Texts.enterInvite,
    note: _note,
    onBack: _back,
    buttons: [
      EdrakPillButton(
        Texts.continueOn,
        height: 54,
        waiting: _busy,
        onTap: _inviteFits ? _signIn : null,
      ),
    ],
    children: [
      _field(
        _invite,
        label: Texts.enterInvite,
        keyboard: TextInputType.visiblePassword,
        maxLength: 64,
        onDone: _inviteFits ? _signIn : null,
      ),
    ],
  );

  bool get _inviteFits => _invite.text.trim().isNotEmpty;

  Widget _field(
    TextEditingController controller, {
    required String label,
    required TextInputType keyboard,
    required int maxLength,
    required VoidCallback? onDone,
    String? autofill,
    bool digits = false,
    ValueChanged<String>? onChanged,
  }) => EdrakFieldBox(
    child: Semantics(
      label: label,
      child: EdrakTextInput(
        hint: '',
        style: digits
            ? EdrakType.titleSection600.copyWith(letterSpacing: EdrakSpace.s12)
            : EdrakType.body400,
        controller: controller,
        keyboard: keyboard,
        autofill: autofill,
        maxLength: maxLength,
        digits: digits,
        align: digits ? TextAlign.center : TextAlign.start,
        focused: true,
        action: TextInputAction.done,
        onChanged: (text) {
          setState(() => _note = null);
          onChanged?.call(text);
        },
        onSubmitted: (_) => onDone?.call(),
      ),
    ),
  );
}
