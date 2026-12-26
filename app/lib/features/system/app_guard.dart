import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:edrak/data/call_keeper.dart';
import 'package:edrak/data/local/current_call.dart';
import 'package:edrak/data/local/store.dart';
import 'package:edrak/data/local/store_data.dart';
import 'package:edrak/data/models/values.dart';
import 'package:edrak/data/push_address.dart';
import 'package:edrak/features/profile/about_page.dart';
import 'package:edrak/features/profile/leave_account.dart';
import 'package:edrak/features/system/versions.dart';
import 'package:edrak/design/motion.dart';
import 'package:edrak/platform/call_phone.dart';
import 'package:edrak/platform/pushes.dart';
import 'package:edrak/router.dart';

/// What can change the page from outside, whichever page is open: the server signs this phone out, the app is too old,
/// or the person tapped a push.
class AppGuard extends ConsumerStatefulWidget {
  const AppGuard({required this.router, required this.child, super.key});

  final GoRouter router;
  final Widget child;

  @override
  ConsumerState<AppGuard> createState() => _AppGuardState();
}

class _AppGuardState extends ConsumerState<AppGuard> {
  /// What the store last said. Reading the store here would start the connection, also before the sign-in.
  StoreData? _data;

  /// The chat of a push. It waits until the chats are there.
  String? _wanted;
  StreamSubscription<String>? _taps;
  bool _planned = false;

  /// The page of a call is open, so it may lie over the lock of the phone.
  Timer? _callShows;

  @override
  void initState() {
    super.initState();
    widget.router.routerDelegate.addListener(_plan);
    final pushes = ref.read(pushesProvider);
    _taps = pushes.later.listen(_want);
    unawaited(pushes.first().then(_want));
  }

  @override
  void dispose() {
    widget.router.routerDelegate.removeListener(_plan);
    unawaited(_taps?.cancel());
    _callShows?.cancel();
    super.dispose();
  }

  void _want(String? chatId) {
    if (chatId == null || !mounted) return;
    _wanted = chatId;
    _plan();
  }

  /// Not at once: a page may be on its way in.
  void _plan() {
    if (_planned) return;
    _planned = true;
    scheduleMicrotask(() {
      _planned = false;
      if (mounted) _look();
    });
  }

  void _look() {
    final data = _data;
    if (data == null) return;
    final router = widget.router;
    if (router.routerDelegate.currentConfiguration.isEmpty) return;
    final here = router.state.matchedLocation;
    _overTheLock(data, here);

    if (data.signedOut case final why?) {
      _data = null;
      unawaited(
        forgetAccount(
          ProviderScope.containerOf(context, listen: false),
          router,
          page: Routes.signedOut(why),
          // The same person comes back.
          forGood:
              why == SignedOutWhy.deleted || why == SignedOutWhy.otherPhone,
        ),
      );
      return;
    }

    final tooOld = isTooOld(ref.read(versionProvider).value, data.config);
    if (here == Routes.update) {
      if (!tooOld) router.go(Routes.chats);
      return;
    }
    if (_outside(here)) return;
    // Nobody is torn out of a call or out of the steps of Help now.
    if (tooOld && data.call == null && !here.startsWith(Routes.help(''))) {
      router.go(Routes.update);
      return;
    }
    _openWanted(data, here);
  }

  /// Only the page of a call may lie there. Whoever holds the phone must not get to the chats that way.
  void _overTheLock(StoreData data, String here) {
    final call = data.call;
    if (here == Routes.call && call != null) {
      // Not while the page under it can still be seen.
      _callShows ??= Timer(EdrakMotions.settle, () {
        unawaited(ref.read(callPhoneProvider).showCall());
      });
    } else if (_callShows case final timer?) {
      timer.cancel();
      _callShows = null;
      final goesOn = call != null && !call.over;
      unawaited(ref.read(callPhoneProvider).leaveCall(ask: goesOn));
    }
  }

  void _openWanted(StoreData data, String here) {
    final wanted = _wanted;
    if (wanted == null) return;
    // It would hide the page of a call that still rings.
    if (data.call case CurrentCall(:final state, over: false)
        when state != CallState.connected) {
      return;
    }
    if (!data.chats.containsKey(wanted)) {
      // The id comes from outside. A chat that is not mine opens nothing.
      if (data.loaded) _wanted = null;
      return;
    }
    _wanted = null;
    if (here == Routes.chat(wanted)) return;
    // The list lies under the chat, so that "Back" leads there.
    final router = widget.router;
    router.go(Routes.chats);
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        if (mounted) router.push(Routes.chat(wanted)).ignore();
      })
      ..scheduleFrame();
  }

  /// Pages of somebody who is not signed in, or has not finished joining.
  static bool _outside(String page) =>
      page == Routes.welcome ||
      page == Routes.signIn ||
      page == Routes.permissions ||
      page == Routes.team ||
      page.startsWith(Routes.join) ||
      page.startsWith('/signed-out/');

  @override
  Widget build(BuildContext context) {
    // Weak: only looks when somebody else needs the store.
    ref
      ..listen(storeProvider, (_, data) {
        _data = data;
        _plan();
      }, weak: true)
      ..listen(versionProvider, (_, _) => _plan())
      ..listen(pushAddressProvider, (_, _) {})
      ..listen(callKeeperProvider, (_, _) {});
    return widget.child;
  }
}
