import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:edrak/data/local/store.dart';
import 'package:edrak/data/local/store_data.dart';
import 'package:edrak/data/models/decision.dart';
import 'package:edrak/data/models/values.dart';
import 'package:edrak/design/widgets/pills.dart';
import 'package:edrak/design/widgets/warning_card.dart';
import 'package:edrak/features/protection/warning_texts.dart';
import 'package:edrak/texts.dart';

/// Between the messages and the chat box: the warning card, or the pill that stays after hiding it.
class WarningPlace extends ConsumerWidget {
  const WarningPlace({
    required this.chat,
    required this.onBlock,
    required this.onHelp,
    required this.onDetails,
    this.blocked = false,
    super.key,
  });

  final Chat chat;
  final VoidCallback onBlock;

  /// Opens Help now.
  final VoidCallback onHelp;
  final VoidCallback onDetails;

  /// The person can ask for nothing more, so only the steps of Help now stay.
  final bool blocked;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final decision = chat.current;
    if (decision == null || !chat.warned) return const SizedBox.shrink();
    if (blocked && decision.level != Level.helpNow) {
      return const SizedBox.shrink();
    }
    final store = ref.read(storeProvider.notifier);

    final Widget child;
    if (decision.level == Level.helpNow) {
      child = EdrakWarningPill(shortText(decision), onShow: onHelp);
    } else if (chat.hidden) {
      child = EdrakWarningPill(
        shortText(decision),
        onShow: () => store.showWarning(chat.id),
      );
    } else {
      final texts = cardTexts(decision);
      child = _Displayed(
        decision,
        key: ValueKey('card ${texts.title}'),
        child: EdrakWarningCard(
          title: texts.title,
          line: texts.line,
          first: Texts.block,
          second: texts.done,
          onFirst: onBlock,
          onSecond: () {
            store.feedback(
              decision,
              FeedbackKind.alreadyDidIt,
              slotId: slotIdOf(decision),
            );
            onHelp();
          },
          onHide: () {
            store
              ..feedback(
                decision,
                FeedbackKind.dismiss,
                slotId: slotIdOf(decision),
              )
              ..hideWarning(chat.id);
          },
          onDetails: onDetails,
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: child,
    );
  }
}

/// Tells the server once that this card is really on the screen (P18).
class _Displayed extends ConsumerStatefulWidget {
  const _Displayed(this.decision, {required this.child, super.key});

  final Decision decision;
  final Widget child;

  @override
  ConsumerState<_Displayed> createState() => _DisplayedState();
}

class _DisplayedState extends ConsumerState<_Displayed> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref
          .read(storeProvider.notifier)
          .feedback(
            widget.decision,
            FeedbackKind.displayed,
            slotId: slotIdOf(widget.decision),
          );
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
