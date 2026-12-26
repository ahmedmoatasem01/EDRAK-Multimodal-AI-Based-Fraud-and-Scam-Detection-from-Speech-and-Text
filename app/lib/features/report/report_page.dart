import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import 'package:edrak/data/local/store.dart';
import 'package:edrak/data/local/store_data.dart';
import 'package:edrak/data/models/values.dart';
import 'package:edrak/design/widgets/check_row.dart';
import 'package:edrak/design/widgets/pill_button.dart';
import 'package:edrak/features/join/signed_in.dart';
import 'package:edrak/features/report/report_saved.dart';
import 'package:edrak/features/shell/form_page.dart';
import 'package:edrak/texts.dart';

const _reasons = {
  ReportReason.scam: Texts.reasonScam,
  ReportReason.fakeIdentity: Texts.reasonFake,
  ReportReason.abuse: Texts.reasonAbuse,
  ReportReason.other: Texts.reasonOther,
};

/// "Report {name}". The person does not get to know.
class ReportPage extends ConsumerStatefulWidget {
  const ReportPage(this.accountId, {super.key});

  final String accountId;

  @override
  ConsumerState<ReportPage> createState() => _ReportPageState();
}

class _ReportPageState extends ConsumerState<ReportPage> {
  /// The same for every try, so that the server saves it once.
  final _clientId = const Uuid().v4();
  ReportReason? _reason;
  bool _busy = false;
  bool _saved = false;
  String? _problem;

  Future<void> _send(ReportReason reason) async {
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      await ref
          .read(storeProvider.notifier)
          .reportPerson(widget.accountId, reason, clientId: _clientId);
      if (mounted) setState(() => _saved = true);
    } on Exception catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _problem = problemText(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = ref.watch(
      storeProvider.select((data) => data.people[widget.accountId]?.name),
    );
    final title = name == null ? Texts.reportIt : Texts.report(name);
    if (_saved) return ReportSaved(title);
    final reason = _reason;
    return FormPage(
      title: title,
      note: _problem,
      onBack: context.pop,
      buttons: [
        EdrakPillButton(
          Texts.send,
          waiting: _busy,
          onTap: reason == null ? null : () => _send(reason),
        ),
      ],
      children: [
        for (final MapEntry(:key, :value) in _reasons.entries)
          EdrakCheckRow(
            value,
            checked: key == reason,
            onChanged: _busy ? null : (_) => setState(() => _reason = key),
          ),
      ],
    );
  }
}
