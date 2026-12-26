import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:edrak/data/local/store.dart';
import 'package:edrak/design/icons.dart';
import 'package:edrak/design/tokens.dart';
import 'package:edrak/design/typography.dart';
import 'package:edrak/design/widgets/press.dart';
import 'package:edrak/features/call/call_time.dart';
import 'package:edrak/router.dart';
import 'package:edrak/texts.dart';

/// The way back to a call that runs behind this page. Empty without a call.
class CallBar extends ConsumerWidget {
  const CallBar({this.margin = EdgeInsets.zero, super.key});

  /// Only there when the bar is.
  final EdgeInsets margin;

  static bool shows(WidgetRef ref) => ref.watch(
    storeProvider.select((data) => data.call != null && !data.call!.over),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!shows(ref)) return const SizedBox.shrink();
    final since = ref.watch(
      storeProvider.select((data) => data.call?.connectedAt),
    );
    final warned = ref.watch(
      storeProvider.select((data) => data.call?.warning != null),
    );
    final ink = warned ? EdrakColours.wcardInk : EdrakColours.accentInk;
    final style = EdrakType.note500.copyWith(color: ink);
    return Padding(
      padding: margin,
      child: EdrakPress(
        onTap: () => context.push(Routes.call),
        child: Container(
          constraints: const BoxConstraints(minHeight: EdrakTouch.minTarget),
          padding: const EdgeInsets.symmetric(
            horizontal: EdrakSpace.s16,
            vertical: EdrakSpace.s8,
          ),
          decoration: BoxDecoration(
            color: warned ? EdrakColours.wcard : EdrakColours.accent,
            borderRadius: BorderRadius.circular(EdrakRadius.tile),
          ),
          child: Row(
            children: [
              EdrakIcon(EdrakIcons.phone, size: 18, color: ink),
              const SizedBox(width: EdrakSpace.s10),
              Expanded(child: Text(Texts.backToCall, style: style)),
              if (since != null) CallTime(since, style: style),
            ],
          ),
        ),
      ),
    );
  }
}
