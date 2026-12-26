import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:edrak/data/backend_provider.dart';
import 'package:edrak/data/local/store.dart';
import 'package:edrak/design/motion.dart';
import 'package:edrak/design/tokens.dart';
import 'package:edrak/design/widgets/footer.dart';
import 'package:edrak/features/shell/edges.dart';
import 'package:edrak/platform/call_phone.dart';
import 'package:edrak/router.dart';

/// The frame of Chats, Calls and Shield: the page, the fade under it, and the footer.
class ShellScreen extends ConsumerWidget {
  const ShellScreen(this.pages, {super.key});

  final StatefulNavigationShell pages;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref
      ..watch(scriptedPersonProvider)
      // Every call opens its page by itself, also over a chat. Leaving that page does not open it again.
      ..listen(storeProvider.select((data) => data.call?.number), (_, number) {
        if (number != null) context.push(Routes.call);
      })
      // The card must be seen (rule R4). The chat of the call shows its own card.
      ..listen(storeProvider.select((data) => data.call), (before, call) {
        final now = call?.warning;
        if (now == null || call!.over || call.hidden) return;
        final here = GoRouter.of(context).state.matchedLocation;
        final app = WidgetsBinding.instance.lifecycleState;
        final away = app != null && app != AppLifecycleState.resumed;
        if (away && now.ui.fullScreen && now != before?.warning) {
          // The phone is about to show it over the lock, where only the page of a call may lie.
          if (here != Routes.call) context.push(Routes.call);
          return;
        }
        if (before?.warning != null && !before!.hidden) return;
        if (here == Routes.call ||
            here == Routes.chat(call.conversationId) ||
            here == Routes.help(call.conversationId)) {
          return;
        }
        context.push(Routes.call);
      });
    final tab = EdrakTab.values[pages.currentIndex];
    final inCall = ref.watch(
      storeProvider.select((data) => data.call?.over == false),
    );
    return PopScope(
      // Back goes to Chats first, and only from there out of the app. A call goes on without its page.
      canPop: tab == EdrakTab.chats && !inCall,
      onPopInvokedWithResult: (popped, _) {
        if (popped) return;
        if (tab == EdrakTab.chats) {
          unawaited(ref.read(callPhoneProvider).hide());
        } else {
          pages.goBranch(EdrakTab.chats.index);
        }
      },
      child: ShellFrame(
        tab: tab,
        newAlert: ref.watch(storeProvider.select((data) => data.newAlert)),
        onTab: (tab) => pages.goBranch(tab.index),
        onNewChat: () => context.push(Routes.newChat),
        onNewCall: () => context.push(Routes.newCall),
        child: pages,
      ),
    );
  }
}

/// The frame without the router, so that a picture test can show it.
class ShellFrame extends StatelessWidget {
  const ShellFrame({
    required this.tab,
    required this.onTab,
    required this.onNewChat,
    required this.onNewCall,
    required this.child,
    this.newAlert = false,
    super.key,
  });

  final EdrakTab tab;
  final ValueChanged<EdrakTab> onTab;
  final VoidCallback onNewChat;
  final VoidCallback onNewCall;
  final bool newAlert;
  final Widget child;

  /// How much of the page the footer covers. Lists keep this much free at their end.
  static double covered(BuildContext context) =>
      bottomEdge(context, 24) + 60 + 20;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: EdrakColours.bgChats,
    // The footer stays behind the keyboard.
    resizeToAvoidBottomInset: false,
    body: Stack(
      children: [
        Positioned.fill(child: child),
        const Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: 140,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [EdrakColours.fade0, EdrakColours.fade1],
                  stops: [0, .75],
                ),
              ),
            ),
          ),
        ),
        Positioned(
          left: EdrakSpace.screenSide,
          right: EdrakSpace.screenSide,
          bottom: bottomEdge(context, 24),
          child: EdrakFooter(
            tab: tab,
            onTab: onTab,
            onNewChat: onNewChat,
            onNewCall: onNewCall,
            newAlert: newAlert,
          ),
        ),
      ],
    ),
  );
}

/// The three pages. The one that comes to the front rises a little and fades in, and all keep their place in the list.
class ShellPages extends StatelessWidget {
  const ShellPages({required this.index, required this.children, super.key});

  final int index;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      for (final (number, child) in children.indexed)
        Positioned.fill(
          child: Offstage(
            offstage: number != index,
            child: TickerMode(
              enabled: number == index,
              child: _Swap(shown: number == index, child: child),
            ),
          ),
        ),
    ],
  );
}

class _Swap extends StatefulWidget {
  const _Swap({required this.shown, required this.child});

  final bool shown;
  final Widget child;

  @override
  State<_Swap> createState() => _SwapState();
}

class _SwapState extends State<_Swap> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this, value: 1);

  @override
  void didUpdateWidget(_Swap old) {
    super.didUpdateWidget(old);
    if (widget.shown && !old.shown) {
      _controller
        ..duration = EdrakMotions.listSwap.of(context).duration
        ..forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final curve = EdrakMotions.listSwap.of(context).curve;
    final way = reduceMotionOf(context) ? 0.0 : EdrakMotions.listSwapRise;
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        final value = curve.transform(_controller.value);
        return Transform.translate(
          offset: Offset(0, way * (1 - value)),
          child: Opacity(opacity: value, child: child),
        );
      },
    );
  }
}
