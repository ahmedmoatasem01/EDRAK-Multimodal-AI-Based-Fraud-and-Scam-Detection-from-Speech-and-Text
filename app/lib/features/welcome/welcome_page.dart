import 'package:edrak/config.dart';
import 'package:edrak/data/backend_provider.dart';
import 'package:edrak/data/repositories/backend.dart';
import 'package:edrak/features/welcome/welcome_screen.dart';
import 'package:edrak/router.dart';
import 'package:edrak/texts.dart';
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

  /// The fake back end takes any token. Google's own window comes with task 4.5.
  Future<void> _google() async {
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      await ref.read(backendProvider).signInWithGoogle(idToken: '');
      if (mounted) context.go(Routes.chats);
    } on OfflineException {
      _problem = Texts.noConnection;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => WelcomeScreen(
    busy: _busy,
    problem: _problem,
    onGoogle: _google,
    // The email pages come with task 2.12. Until then the button goes the same way.
    onEmail: _google,
    onLogo: Config.flavour == 'dev' ? () => context.push(Routes.team) : null,
  );
}
