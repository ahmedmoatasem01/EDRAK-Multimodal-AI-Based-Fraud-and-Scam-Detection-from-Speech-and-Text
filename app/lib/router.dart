import 'package:go_router/go_router.dart';

import 'package:edrak/config.dart';
import 'package:edrak/features/calls/calls_page.dart';
import 'package:edrak/features/chats/chats_page.dart';
import 'package:edrak/features/gallery/dev_menu_screen.dart';
import 'package:edrak/features/gallery/later_screen.dart';
import 'package:edrak/features/shell/shell_screen.dart';
import 'package:edrak/features/shield/shield_page.dart';
import 'package:edrak/features/welcome/welcome_page.dart';

/// The addresses of the pages inside the app. The user never sees them.
abstract final class Routes {
  static const welcome = '/';
  static const chats = '/chats';
  static const calls = '/calls';
  static const shield = '/shield';
  static const newChat = '/new-chat';
  static const newCall = '/new-call';
  static const me = '/me';
  static const team = '/team';

  static String chat(String id) => '/chat/$id';
}

GoRouter edrakRouter() => GoRouter(
  routes: [
    GoRoute(path: Routes.welcome, builder: (_, _) => const WelcomePage()),
    StatefulShellRoute(
      builder: (_, _, pages) => ShellScreen(pages),
      navigatorContainerBuilder: (_, pages, children) =>
          ShellPages(index: pages.currentIndex, children: children),
      branches: [
        StatefulShellBranch(
          routes: [
            GoRoute(path: Routes.chats, builder: (_, _) => const ChatsPage()),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(path: Routes.calls, builder: (_, _) => const CallsPage()),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(path: Routes.shield, builder: (_, _) => const ShieldPage()),
          ],
        ),
      ],
    ),
    GoRoute(
      path: Routes.chat(':id'),
      builder: (_, _) => const LaterScreen('Chat', task: '2.4'),
    ),
    GoRoute(
      path: Routes.newChat,
      builder: (_, _) => const LaterScreen('New chat', task: '2.14'),
    ),
    GoRoute(
      path: Routes.newCall,
      builder: (_, _) => const LaterScreen('New call', task: '2.14'),
    ),
    GoRoute(
      path: Routes.me,
      builder: (_, _) => const LaterScreen('Your profile', task: '2.16'),
    ),
    if (Config.flavour == 'dev')
      GoRoute(path: Routes.team, builder: (_, _) => const DevMenuScreen()),
  ],
);
