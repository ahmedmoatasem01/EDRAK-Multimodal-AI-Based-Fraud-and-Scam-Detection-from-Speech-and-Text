import 'package:edrak/config.dart';
import 'package:edrak/features/gallery/dev_menu_screen.dart';
import 'package:edrak/features/gallery/script_screen.dart';
import 'package:edrak/features/welcome/welcome_page.dart';
import 'package:go_router/go_router.dart';

/// The addresses of the pages inside the app. No id of a message or a person is ever shown to the user.
abstract final class Routes {
  static const welcome = '/';
  static const chats = '/chats';
  static const team = '/team';
}

GoRouter edrakRouter() => GoRouter(
  routes: [
    GoRoute(path: Routes.welcome, builder: (_, _) => const WelcomePage()),
    // The list of chats comes with task 2.3.
    GoRoute(path: Routes.chats, builder: (_, _) => const ScriptScreen()),
    if (Config.flavour == 'dev')
      GoRoute(path: Routes.team, builder: (_, _) => const DevMenuScreen()),
  ],
);
