import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import 'package:edrak/config.dart';
import 'package:edrak/data/backend_provider.dart';
import 'package:edrak/data/models/rest.dart';
import 'package:edrak/data/models/values.dart';
import 'package:edrak/design/tokens.dart';
import 'package:edrak/design/typography.dart';
import 'package:edrak/design/widgets/pill_button.dart';
import 'package:edrak/design/widgets/search_field.dart';
import 'package:edrak/features/join/signed_in.dart';
import 'package:edrak/features/report/report_saved.dart';
import 'package:edrak/features/shell/form_page.dart';
import 'package:edrak/texts.dart';

/// Whether this build is for the testers of the pilot. Tests set it.
final pilotProvider = Provider<bool>((_) => Config.flavour == 'pilot');

/// Pilot only: a payment and a code that go nowhere. The server gets to know that one of them was given in this chat, to
/// see whether the warning came first (objective O4). What was typed stays in the field and dies with the page.
class TestPaymentPage extends ConsumerStatefulWidget {
  const TestPaymentPage(this.chatId, {super.key});

  final String chatId;

  @override
  ConsumerState<TestPaymentPage> createState() => _TestPaymentPageState();
}

class _TestPaymentPageState extends ConsumerState<TestPaymentPage> {
  final _amount = TextEditingController();
  final _code = TextEditingController();

  /// The same for every try, so that the server counts it once.
  final _clientIds = {
    for (final kind in SandboxKind.values) kind: const Uuid().v4(),
  };
  SandboxKind? _busy;
  bool _saved = false;
  String? _problem;

  @override
  void dispose() {
    _amount.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _do(SandboxKind kind) async {
    if (_busy != null) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = kind;
      _problem = null;
    });
    try {
      await ref
          .read(backendProvider)
          .sandboxAction(
            SandboxAction(
              clientId: _clientIds[kind]!,
              conversationId: widget.chatId,
              kind: kind,
            ),
          );
      if (!mounted) return;
      _amount.clear();
      _code.clear();
      setState(() => _saved = true);
    } on Exception catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = null;
        _problem = problemText(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_saved) return const ReportSaved(Texts.testPayment);
    return FormPage(
      title: Texts.testPayment,
      note: _problem,
      onBack: context.pop,
      buttons: const [],
      children: [
        Text(
          Texts.testNote,
          style: EdrakType.body400.copyWith(color: EdrakColours.ink2),
        ),
        const SizedBox(height: EdrakSpace.s20),
        ..._part(SandboxKind.testPayment, _amount, Texts.amount, Texts.pay),
        const SizedBox(height: EdrakSpace.s20),
        ..._part(SandboxKind.testCode, _code, Texts.testCode, Texts.send),
      ],
    );
  }

  List<Widget> _part(
    SandboxKind kind,
    TextEditingController field,
    String label,
    String button,
  ) => [
    Text(label, style: EdrakType.note400.copyWith(color: EdrakColours.ink2)),
    const SizedBox(height: EdrakSpace.s6),
    EdrakFieldBox(
      child: Semantics(
        label: label,
        child: EdrakTextInput(
          hint: '',
          style: EdrakType.body400,
          controller: field,
          keyboard: TextInputType.number,
          digits: true,
          // Too short for the number of a real card.
          maxLength: 8,
          action: TextInputAction.done,
          onChanged: (_) => setState(() => _problem = null),
        ),
      ),
    ),
    const SizedBox(height: EdrakSpace.s12),
    EdrakPillButton(
      button,
      small: true,
      waiting: _busy == kind,
      onTap: field.text.isEmpty || _busy != null ? null : () => _do(kind),
    ),
  ];
}
