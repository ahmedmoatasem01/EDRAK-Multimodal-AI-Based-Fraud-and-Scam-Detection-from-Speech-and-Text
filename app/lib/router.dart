import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:edrak/config.dart';
import 'package:edrak/data/models/values.dart';
import 'package:edrak/features/call/call_screen.dart';
import 'package:edrak/features/calls/calls_page.dart';
import 'package:edrak/features/chat/chat_screen.dart';
import 'package:edrak/features/chats/chats_page.dart';
import 'package:edrak/features/contacts/add_person_page.dart';
import 'package:edrak/features/contacts/people_page.dart';
import 'package:edrak/features/contacts/person_page.dart';
import 'package:edrak/features/gallery/dev_menu_screen.dart';
import 'package:edrak/features/help/help_screen.dart';
import 'package:edrak/features/join/join_page.dart';
import 'package:edrak/features/join/sign_in_page.dart';
import 'package:edrak/features/onboarding/permissions_page.dart';
import 'package:edrak/features/profile/about_page.dart';
import 'package:edrak/features/profile/blocked_page.dart';
import 'package:edrak/features/profile/privacy_page.dart';
import 'package:edrak/features/profile/profile_page.dart';
import 'package:edrak/features/report/missed_scam_page.dart';
import 'package:edrak/features/report/report_page.dart';
import 'package:edrak/features/sandbox/test_payment_page.dart';
import 'package:edrak/features/shell/shell_screen.dart';
import 'package:edrak/features/shield/shield_page.dart';
import 'package:edrak/features/system/system_page.dart';
import 'package:edrak/features/welcome/welcome_page.dart';

/// The addresses of the pages inside the app. The user never sees them.
abstract final class Routes {
  static const welcome = '/';
  static const signIn = '/sign-in';
  static const join = '/join';
  static const name = '/join/name';
  static const permissions = '/permissions';
  static const chats = '/chats';
  static const calls = '/calls';
  static const shield = '/shield';
  static const newChat = '/new-chat';
  static const newCall = '/new-call';
  static const addPerson = '/add-person';
  static const me = '/me';
  static const blocked = '/me/blocked';
  static const privacy = '/me/privacy';
  static const about = '/me/about';
  static const licences = '/me/about/licences';
  static const call = '/call';
  static const missedScams = '/missed-scam';
  static const update = '/update';
  static const team = '/team';

  static String chat(String id) => '/chat/$id';
  static String person(String id) => '/person/$id';
  static String help(String id) => '/help/$id';
  static String report(String accountId) => '/report/$accountId';
  static String missedScam(String chatId) => '/missed-scam/$chatId';
  static String signedOut(SignedOutWhy why) => '/signed-out/${why.name}';
  static String testPayment(String chatId) => '/test-payment/$chatId';
}

/// [start] is the first page.
GoRouter edrakRouter({String start = Routes.welcome}) => GoRouter(
  initialLocation: start,
  routes: [
    GoRoute(path: Routes.welcome, builder: (_, _) => const WelcomePage()),
    GoRoute(
      path: Routes.signIn,
      // In the memory only: a sign-in of Google that still needs an invite.
      builder: (_, state) => SignInPage(googleToken: state.extra as String?),
    ),
    GoRoute(path: Routes.join, builder: (_, _) => const JoinPage()),
    GoRoute(path: Routes.name, builder: (_, _) => const JoinPage(agreed: true)),
    GoRoute(
      path: Routes.permissions,
      builder: (_, _) => const PermissionsPage(),
    ),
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
      builder: (_, state) => ChatScreen(state.pathParameters['id']!),
    ),
    GoRoute(path: Routes.newChat, builder: (_, _) => const PeoplePage()),
    GoRoute(
      path: Routes.newCall,
      builder: (_, _) => const PeoplePage(forCall: true),
    ),
    GoRoute(
      path: Routes.addPerson,
      builder: (_, state) => AddPersonPage(
        forCall: state.uri.queryParameters.containsKey('call'),
        // Never in the address (rule of the protocol for emails).
        email: state.extra as String? ?? '',
      ),
    ),
    GoRoute(
      path: Routes.person(':id'),
      builder: (_, state) => PersonPage(state.pathParameters['id']!),
    ),
    GoRoute(path: Routes.call, builder: (_, _) => const CallScreen()),
    GoRoute(
      path: Routes.help(':id'),
      builder: (_, state) => HelpScreen(state.pathParameters['id']!),
    ),
    GoRoute(
      path: Routes.report(':id'),
      builder: (_, state) => ReportPage(state.pathParameters['id']!),
    ),
    GoRoute(
      path: Routes.missedScams,
      builder: (_, _) => const MissedScamChatsPage(),
    ),
    GoRoute(
      path: Routes.missedScam(':id'),
      builder: (_, state) => MissedScamPage(
        state.pathParameters['id']!,
        eventId: state.extra as String?,
      ),
    ),
    GoRoute(path: Routes.me, builder: (_, _) => const ProfilePage()),
    GoRoute(path: Routes.blocked, builder: (_, _) => const BlockedPage()),
    GoRoute(path: Routes.privacy, builder: (_, _) => const PrivacyPage()),
    GoRoute(path: Routes.about, builder: (_, _) => const AboutPage()),
    GoRoute(path: Routes.licences, builder: (_, _) => const LicencesPage()),
    GoRoute(
      path: '/signed-out/:why',
      builder: (_, state) => SignedOutPage(
        SignedOutWhy.values.asNameMap()[state.pathParameters['why']] ??
            SignedOutWhy.expired,
      ),
    ),
    GoRoute(path: Routes.update, builder: (_, _) => const UpdatePage()),
    GoRoute(
      path: Routes.testPayment(':id'),
      // Only the pilot has it.
      redirect: (context, _) =>
          ProviderScope.containerOf(context, listen: false).read(pilotProvider)
          ? null
          : Routes.chats,
      builder: (_, state) => TestPaymentPage(state.pathParameters['id']!),
    ),
    if (Config.flavour == 'dev')
      GoRoute(path: Routes.team, builder: (_, _) => const DevMenuScreen()),
  ],
);
