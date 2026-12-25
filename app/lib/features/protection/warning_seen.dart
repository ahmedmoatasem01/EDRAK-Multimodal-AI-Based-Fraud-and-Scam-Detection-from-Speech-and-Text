import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:edrak/data/local/store.dart';
import 'package:edrak/data/models/decision.dart';
import 'package:edrak/data/models/values.dart';
import 'package:edrak/features/protection/warning_texts.dart';

/// Tells the server once that this card is really on the screen (P18).
class WarningSeen extends ConsumerStatefulWidget {
  const WarningSeen(this.decision, {required this.child, super.key});

  final Decision decision;
  final Widget child;

  @override
  ConsumerState<WarningSeen> createState() => _WarningSeenState();
}

class _WarningSeenState extends ConsumerState<WarningSeen> {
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
