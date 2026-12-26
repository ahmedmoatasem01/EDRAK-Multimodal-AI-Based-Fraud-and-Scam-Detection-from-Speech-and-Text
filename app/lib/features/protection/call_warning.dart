import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:edrak/data/local/store.dart';
import 'package:edrak/data/models/decision.dart';
import 'package:edrak/data/models/values.dart';
import 'package:edrak/design/widgets/pills.dart';
import 'package:edrak/design/widgets/warning_card.dart';
import 'package:edrak/features/protection/warning_seen.dart';
import 'package:edrak/features/protection/warning_texts.dart';
import 'package:edrak/texts.dart';

/// At the top of a call: the card, or the bar that stays after hiding it until the call ends.
class CallWarning extends ConsumerWidget {
  const CallWarning(
    this.decision, {
    required this.hidden,
    required this.onHelp,
    required this.onDetails,
    super.key,
  });

  final Decision decision;
  final bool hidden;

  /// Opens Help now.
  final VoidCallback onHelp;
  final VoidCallback onDetails;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.read(storeProvider.notifier);
    final helpNow = decision.level == Level.helpNow;
    if (hidden) {
      return EdrakWarningPill(
        shortText(decision),
        inCall: true,
        onDetails: onDetails,
        onShow: helpNow ? onHelp : store.showCallWarning,
      );
    }
    final ask = askOf(decision);
    void tell(FeedbackKind kind) =>
        store.feedback(decision, kind, slotId: slotIdOf(decision));
    return WarningSeen(
      decision,
      key: ValueKey('card ${ask.name} ${decision.level.name}'),
      child: EdrakWarningCard(
        title: Texts.hangUp,
        line: Texts.theyWant(ask.thing),
        first: Texts.endCall,
        second: ask.done,
        inCall: true,
        onFirst: store.endCall,
        onSecond: () {
          if (!helpNow) tell(FeedbackKind.alreadyDidIt);
          store.hideCallWarning();
          onHelp();
        },
        onHide: () {
          tell(FeedbackKind.dismiss);
          store.hideCallWarning();
        },
        onDetails: onDetails,
      ),
    );
  }
}
