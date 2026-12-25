import 'package:edrak/config.dart';
import 'package:edrak/data/backend_provider.dart';
import 'package:edrak/data/repositories/backend.dart';
import 'package:edrak/features/join/google_window.dart';
import 'package:edrak/features/join/signed_in.dart';
import 'package:edrak/features/welcome/welcome_screen.dart';
import 'package:edrak/router.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Joins [WelcomeScreen] with the back end and the other pages.
class WelcomePage extends ConsumerStatefulWidget {
  const WelcomePage({super.key});

  @override
  ConsumerState<WelcomePage> createState() => _WelcomePageState();
}

class _WelcomePageState extends ConsumerState<WelcomePage> {
  bool _busy = false;
  String? _problem;

  Future<void> _google(GoogleWindow window) async {
    setState(() {
      _busy = true;
      _problem = null;
    });
    String? token;
    try {
      token = await window();
      if (token == null || !mounted) return;
      final isNew = await ref
          .read(backendProvider)
          .signInWithGoogle(idToken: token);
      if (!mounted) return;
      final next = await pageAfterSignIn(ref, isNew: isNew);
      if (mounted) context.go(next);
    } on BackendException catch (error) {
      if (!mounted) return;
      if (error.code == 'invite_needed') {
        context.push(Routes.signIn, extra: token).ignore();
      } else if (closedAccountPage(error) case final page?) {
        context.go(page);
      } else {
        _problem = problemText(error);
      }
    } on OfflineException catch (error) {
      _problem = problemText(error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => WelcomeScreen(
    busy: _busy,
    problem: _problem,
    onGoogle: switch (ref.watch(googleTokenProvider)) {
      final window? => () => _google(window),
      null => null,
    },
    onEmail: () => context.push(Routes.signIn),
    onLogo: Config.flavour == 'dev' ? () => context.push(Routes.team) : null,
  );
}
