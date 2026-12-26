import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:edrak/data/local/store.dart';
import 'package:edrak/data/models/decision.dart';
import 'package:edrak/data/models/values.dart';
import 'package:edrak/design/tokens.dart';
import 'package:edrak/design/typography.dart';
import 'package:edrak/design/widgets/pill_button.dart';
import 'package:edrak/design/widgets/sheet.dart';
import 'package:edrak/features/join/signed_in.dart';
import 'package:edrak/features/protection/warning_texts.dart';
import 'package:edrak/router.dart';
import 'package:edrak/texts.dart';
import 'package:go_router/go_router.dart';

/// Opens the full reason of [decision]. [onNotScam] runs when the server has saved "Not a scam".
Future<void> showDetails(
  BuildContext context,
  Decision decision, {
  VoidCallback? onNotScam,
}) async {
  final report = await showEdrakSheet<bool>(
    context,
    builder: (_) => DetailsSheet(decision, onNotScam: onNotScam),
  );
  if (!(report ?? false) || !context.mounted) return;
  final id = decision.conversationId;
  final account = ProviderScope.containerOf(
    context,
    listen: false,
  ).read(storeProvider).chats[id]?.accountId;
  context
      .push(account == null ? Routes.missedScam(id) : Routes.report(account))
      .ignore();
}

/// The two actions that the card does not show: "Not a scam" and "Report".
class DetailsSheet extends ConsumerStatefulWidget {
  const DetailsSheet(this.decision, {this.onNotScam, super.key});

  final Decision decision;
  final VoidCallback? onNotScam;

  @override
  ConsumerState<DetailsSheet> createState() => _DetailsSheetState();
}

class _DetailsSheetState extends ConsumerState<DetailsSheet> {
  bool _waiting = false;
  bool _saved = false;
  String? _problem;

  Future<void> _notScam() async {
    if (!ref.read(storeProvider).online) {
      setState(() => _problem = Texts.noConnection);
      return;
    }
    setState(() {
      _waiting = true;
      _problem = null;
    });
    final decision = widget.decision;
    final done = widget.onNotScam;
    try {
      await ref
          .read(storeProvider.notifier)
          .feedback(
            decision,
            FeedbackKind.markFalseAlarm,
            slotId: slotIdOf(decision),
          );
    } on Exception catch (error) {
      if (mounted) {
        setState(() {
          _waiting = false;
          _problem = problemText(error);
        });
      }
      return;
    }
    done?.call();
    if (mounted) setState(() => _saved = true);
  }

  @override
  Widget build(BuildContext context) {
    final texts = detailTexts(widget.decision);
    return EdrakSheet(
      title: texts.title,
      children: [
        Text(
          texts.text,
          style: EdrakType.body400.copyWith(color: EdrakColours.ink2),
        ),
        const SizedBox(height: EdrakSpace.s20),
        if (_problem case final problem?) ...[
          Semantics(
            liveRegion: true,
            child: Text(
              problem,
              style: EdrakType.note400.copyWith(
                color: EdrakColours.cautionText,
              ),
            ),
          ),
          const SizedBox(height: EdrakSpace.s12),
        ],
        if (_saved)
          Semantics(
            liveRegion: true,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 54),
              child: const Center(
                child: Text(Texts.thanksSaved, style: EdrakType.body400),
              ),
            ),
          )
        else
          Row(
            children: [
              Expanded(
                child: EdrakPillButton(
                  Texts.notScam,
                  height: 54,
                  kind: EdrakPillKind.secondary,
                  onTap: _waiting ? null : _notScam,
                ),
              ),
              const SizedBox(width: EdrakSpace.s12),
              Expanded(
                child: EdrakPillButton(
                  Texts.reportIt,
                  height: 54,
                  kind: EdrakPillKind.secondary,
                  onTap: () => Navigator.of(context).pop(true),
                ),
              ),
            ],
          ),
      ],
    );
  }
}
