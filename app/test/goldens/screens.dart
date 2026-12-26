import 'dart:async';
import 'dart:math';

import 'package:edrak/data/local/current_call.dart';
import 'package:edrak/data/backend_provider.dart';
import 'package:edrak/data/fake/fake_backend.dart';
import 'package:edrak/data/fake/scripts.dart';
import 'package:edrak/data/local/on_phone.dart';
import 'package:edrak/data/local/store.dart';
import 'package:edrak/data/local/store_data.dart';
import 'package:edrak/features/join/join_page.dart';
import 'package:edrak/features/join/sign_in_page.dart';
import 'package:edrak/design/widgets/footer.dart';
import 'package:edrak/data/models/decision.dart';
import 'package:edrak/data/models/parts.dart';
import 'package:edrak/data/models/phone_message.dart';
import 'package:edrak/data/models/server_message.dart';
import 'package:edrak/data/models/values.dart';
import 'package:edrak/data/repositories/backend.dart';
import 'package:edrak/features/call/call_screen.dart';
import 'package:edrak/features/calls/calls_page.dart';
import 'package:edrak/features/chat/chat_screen.dart';
import 'package:edrak/features/chat/link_sheet.dart';
import 'package:edrak/features/chat/links.dart';
import 'package:edrak/features/chat/note_recorder.dart';
import 'package:edrak/features/chats/chats_page.dart';
import 'package:edrak/features/contacts/add_person_page.dart';
import 'package:edrak/features/contacts/people_page.dart';
import 'package:edrak/features/contacts/person_page.dart';
import 'package:edrak/features/help/bank_number.dart';
import 'package:edrak/features/help/help_screen.dart';
import 'package:edrak/features/profile/blocked_page.dart';
import 'package:edrak/features/profile/privacy_page.dart';
import 'package:edrak/features/profile/profile_page.dart';
import 'package:edrak/features/report/missed_scam_page.dart';
import 'package:edrak/features/report/report_page.dart';
import 'package:edrak/features/sandbox/test_payment_page.dart';
import 'package:edrak/features/shell/shell_screen.dart';
import 'package:edrak/features/shield/shield_page.dart';
import 'package:edrak/features/system/system_page.dart';
import 'package:edrak/features/welcome/welcome_screen.dart';
import 'package:edrak/features/onboarding/permissions_page.dart';
import 'package:edrak/platform/phone_access.dart';
import 'package:edrak/texts.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../picture_data.dart';
import '../still_store.dart';
import '../test_phone.dart';
import '../worst_content.dart';

/// A whole page in one state. [approved] is its picture in `design/ui_handoff/screens`, if it has one.
class ScreenState {
  const ScreenState(this.name, this.builder, {this.approved, this.act});

  final String name;
  final WidgetBuilder builder;
  final String? approved;

  /// What the person does before the picture is taken.
  final Future<void> Function(WidgetTester tester)? act;
}

/// Lets the page come, does what the person does, and lets it come to rest. [pictures] is the time to read icons.
Future<void> loadState(
  WidgetTester tester,
  ScreenState state, {
  Duration pictures = const Duration(milliseconds: 20),
}) async {
  for (var i = 0; i < 8; i++) {
    if (i == 4) {
      if (state.act == null) return;
      await state.act!(tester);
    }
    await tester.runAsync(() => Future<void>.delayed(pictures));
    await tester.pump(const Duration(milliseconds: 300));
  }
}

void _nothing() {}

/// How the server behaves in a picture.
enum _Server { slow, offline, refuses }

/// Answers every request in the same way: never, not reached, or no.
class _Answers implements Backend {
  _Answers(this.how);

  final _Server how;

  @override
  final online = ValueNotifier(false);

  @override
  Stream<ServerMessage> get messages => const Stream.empty();

  @override
  void start() {}

  @override
  bool send(PhoneMessage message) => false;

  @override
  Future<void> close() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => switch (how) {
    _Server.slow => Completer<Never>().future,
    _Server.offline => Future<Never>.error(const OfflineException()),
    _Server.refuses => Future<Never>.error(const BackendException('no')),
  };
}

/// The real store, but it starts with what is in the picture.
class _FilledStore extends Store {
  _FilledStore(StoreData data) : data = contentOfPictures(data);

  final StoreData data;

  @override
  StoreData build() {
    super.build();
    return data;
  }
}

/// One page three times: its request takes long, does not reach the server, and is refused.
List<ScreenState> _asks(
  String name,
  Widget page,
  Future<void> Function(WidgetTester tester) act, {
  StoreData? data,
}) => [
  for (final how in _Server.values)
    ScreenState(
      'screen_${name}_${how.name}',
      (_) => ProviderScope(
        overrides: [
          clockProvider.overrideWithValue(() => pictureTime),
          onPhoneProvider.overrideWithValue(MemoryPhone()),
          backendProvider.overrideWithValue(_Answers(how)),
          storeProvider.overrideWith(
            () => _FilledStore(
              (data ?? _someContacts).copyWith(online: how != _Server.offline),
            ),
          ),
        ],
        child: _OnRoute(page),
      ),
      act: act,
    ),
];

/// A list before it has come: just now, for long, and without a connection.
List<ScreenState> _comes(String name, Widget Function(StoreData data) page) => [
  for (final (state, online, seconds) in [
    ('loading', false, 0),
    ('slow', true, 9),
    ('first_offline', false, 4),
  ])
    ScreenState(
      'screen_${name}_$state',
      (_) => page(StoreData(online: online, me: me)),
      act: (tester) => tester.pump(Duration(seconds: seconds)),
    ),
];

/// A page inside the frame of Chats, Calls and Shield.
Widget _inFrame(EdrakTab tab, StoreData data, Widget page) => withData(
  data,
  ShellFrame(
    tab: tab,
    newAlert: data.newAlert,
    onTab: (_) {},
    onNewChat: _nothing,
    onNewCall: _nothing,
    child: page,
  ),
);

/// A page that asks the back end, which takes no time here.
Widget _join(Widget page) => ProviderScope(
  overrides: [
    backendProvider.overrideWith((_) => FakeBackend(Script.normalChat)),
    storeProvider.overrideWith(() => StillStore(const StoreData(loaded: true))),
  ],
  child: page,
);

final _someContacts = StoreData(
  loaded: true,
  online: true,
  me: me,
  people: {
    for (final one in [
      person('mona', 'Mona Adel'),
      person('bank', 'Horizon Bank', verified: true),
      person('omar', 'Omar', blocked: true),
      person('sara', 'سارة محمود'),
    ])
      one.accountId: one,
  },
);

class _StillRecorder extends NoteRecorder {
  _StillRecorder(this.draft);

  final NoteDraft draft;

  @override
  NoteDraft? build() => draft;
}

/// A sheet needs pages of its own to come up over [page], inside the size of the picture.
class _OnRoute extends StatelessWidget {
  const _OnRoute(this.page);

  final Widget page;

  @override
  Widget build(BuildContext context) => Navigator(
    onGenerateRoute: (_) => MaterialPageRoute<void>(builder: (_) => page),
  );
}

Widget _access(PhoneAccess phone) => ProviderScope(
  overrides: [phoneAccessProvider.overrideWithValue(phone)],
  child: const PermissionsPage(),
);

Future<void> _press(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text));
  await tester.tap(find.text(text));
  await tester.pump(const Duration(seconds: 1));
  await tester.pump(const Duration(seconds: 1));
}

Future<void> _type(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(EditableText), text);
  await tester.pump(const Duration(seconds: 1));
  await tester.pump(const Duration(seconds: 1));
}

final screenStates = <ScreenState>[
  ScreenState(
    'screen_welcome',
    (_) => const WelcomeScreen(onGoogle: _nothing, onEmail: _nothing),
    approved: '01_welcome',
  ),
  ScreenState(
    'screen_welcome_problem',
    (_) => const WelcomeScreen(
      onGoogle: _nothing,
      onEmail: _nothing,
      problem: 'No connection. Try again.',
    ),
  ),
  ScreenState('screen_sign_in', (_) => _join(const SignInPage())),
  ScreenState(
    'screen_sign_in_wrong_code',
    (_) => _join(const SignInPage()),
    act: (tester) async {
      await _type(tester, 'nour@mail.example');
      await _press(tester, Texts.sendCode);
      await _type(tester, '000000');
    },
  ),
  ScreenState(
    'screen_invite',
    (_) => _join(const SignInPage(googleToken: 'new')),
  ),
  ScreenState('screen_consent', (_) => _join(const JoinPage())),
  ScreenState(
    'screen_consent_ticked',
    (_) => _join(const JoinPage()),
    act: (tester) async {
      await _press(tester, Texts.adult);
      await _press(tester, Texts.mayCheck);
    },
  ),
  ScreenState(
    'screen_consent_needed',
    (_) => _join(const JoinPage()),
    act: (tester) => _press(tester, Texts.notNow),
  ),
  ScreenState(
    'screen_name',
    (_) => _join(const JoinPage(agreed: true)),
    act: (tester) => _type(tester, 'Nour Hassan'),
  ),
  ScreenState('screen_permissions', (_) => _access(TestPhone())),
  ScreenState(
    'screen_permissions_refused',
    (_) => _access(
      TestPhone(
        states: {
          Access.notifications: AccessState.refused,
          Access.microphone: AccessState.refused,
          Access.fullScreen: AccessState.ask,
        },
        madeBy: 'Xiaomi',
      ),
    ),
  ),
  ScreenState(
    'screen_permissions_ringing',
    (_) => _access(
      TestPhone(
        states: {for (final access in Access.values) access: AccessState.on},
        madeBy: 'samsung',
      ),
    ),
    act: (tester) => _press(tester, Texts.testRing),
  ),
  ScreenState(
    'screen_new_chat',
    (_) => withData(_someContacts, const PeoplePage()),
  ),
  ScreenState(
    'screen_new_call_empty',
    (_) => withData(
      const StoreData(loaded: true, online: true, me: me),
      const PeoplePage(forCall: true),
    ),
  ),
  ScreenState(
    'screen_add_unknown',
    (_) => _join(const AddPersonPage()),
    act: (tester) async {
      await _type(tester, 'nobody@mail.example');
      await _press(tester, Texts.find);
    },
  ),
  ScreenState(
    'screen_add_found',
    (_) => _join(const AddPersonPage()),
    act: (tester) async {
      await _type(tester, 'hr@mail.example');
      await _press(tester, Texts.find);
    },
  ),
  ScreenState(
    'screen_person_business',
    (_) => withData(
      StoreData(
        loaded: true,
        online: true,
        me: me,
        people: {businessWithSites.accountId: businessWithSites},
      ),
      const PersonPage('bank'),
    ),
  ),
  ScreenState(
    'screen_person_unknown',
    (_) => withData(
      StoreData(
        loaded: true,
        online: true,
        me: me,
        people: {'hr': person('hr', 'HR Department', saved: false)},
      ),
      const PersonPage('hr'),
    ),
  ),
  ScreenState(
    'screen_profile',
    (_) => withData(
      _someContacts,
      const ProfilePage(),
      phone: MemoryPhone({bankNumberKey: '19000'}),
    ),
  ),
  ScreenState(
    'screen_profile_delete',
    (_) => withData(_someContacts, const _OnRoute(ProfilePage())),
    act: (tester) => _press(tester, Texts.deleteAccount),
  ),
  ScreenState(
    'screen_blocked',
    (_) => withData(_someContacts, const BlockedPage()),
  ),
  ScreenState('screen_privacy', (_) => const PrivacyPage()),
  ScreenState(
    'screen_chats',
    (_) => _inFrame(EdrakTab.chats, chatsOfThePicture, const ChatsPage()),
    approved: '02_chats',
  ),
  ScreenState(
    'screen_chats_empty',
    (_) => _inFrame(
      EdrakTab.chats,
      const StoreData(loaded: true, online: true, me: me),
      const ChatsPage(),
    ),
  ),
  ScreenState(
    'screen_chats_offline',
    (_) => _inFrame(
      EdrakTab.chats,
      chatsOfThePicture.copyWith(online: false),
      const ChatsPage(),
    ),
  ),
  ScreenState(
    'screen_chat',
    (_) => withData(chatOfThePicture(), const ChatScreen('chat-bank')),
    approved: '03_chat_warning',
  ),
  ScreenState(
    'screen_chat_warning',
    (_) => withData(warnedChat(), const ChatScreen('chat-bank')),
    approved: '03_chat_warning',
  ),
  ScreenState(
    'screen_chat_warning_hidden',
    (_) => withData(warnedChat(hidden: true), const ChatScreen('chat-bank')),
  ),
  ScreenState(
    'screen_chat_code',
    (_) => withData(warnedChat(hidden: true), const ChatScreen('chat-bank')),
    approved: '03b_chat_hold_to_send',
    act: (tester) => tester.enterText(find.byType(TextField), '482913'),
  ),
  ScreenState(
    'screen_chat_blocked',
    (_) => withData(warnedChat(), const ChatScreen('chat-bank')),
    approved: '03c_chat_blocked',
    act: (tester) => tester.tap(find.text(Texts.block)),
  ),
  ScreenState(
    'screen_chat_blocked_later',
    (_) => withData(warnedChat(blocked: true), const ChatScreen('chat-bank')),
  ),
  ScreenState(
    'screen_chat_states',
    (_) => withData(
      chatOfThePicture(
        online: false,
        facts: {'e4': notCheckedFact('e4')},
        more: [
          line(5, ago(minute: 42), 'Which code?', mine: true),
          line(
            6,
            ago(minute: 42),
            'Hello?',
            mine: true,
            state: LineState.failed,
          ),
          line(
            7,
            ago(minute: 43),
            'أنا مش فاهم',
            mine: true,
            state: LineState.sending,
          ),
        ],
      ),
      const ChatScreen('chat-bank'),
    ),
  ),
  ScreenState(
    'screen_call',
    (_) => withData(callOfThePicture(), const CallScreen()),
    approved: '04_call',
  ),
  ScreenState(
    'screen_call_warning',
    (_) => withData(warnedCall(), const CallScreen()),
    approved: '05_call_warning',
  ),
  ScreenState(
    'screen_call_warning_hidden',
    (_) => withData(warnedCall(hidden: true), const CallScreen()),
  ),
  ScreenState(
    'screen_shield',
    (_) => _inFrame(EdrakTab.shield, shieldOfThePicture(), const ShieldPage()),
    approved: '07_shield',
  ),
  ScreenState(
    'screen_shield_some_off',
    (_) => _inFrame(
      EdrakTab.shield,
      shieldOfThePicture(
        parts: const Parts(
          chats: PartState.on,
          links: PartState.on,
          voiceNotes: PartState.basic,
        ),
      ),
      const ShieldPage(),
    ),
  ),
  ScreenState(
    'screen_shield_off',
    (_) => _inFrame(
      EdrakTab.shield,
      shieldOfThePicture(online: false, empty: true),
      const ShieldPage(),
    ),
  ),
  ScreenState(
    'screen_shield_empty',
    (_) => _inFrame(
      EdrakTab.shield,
      shieldOfThePicture(empty: true),
      const ShieldPage(),
    ),
  ),
  ScreenState(
    'screen_help_now',
    (_) => withData(helpedChat(), const HelpScreen('chat-bank')),
    approved: '06_help_now',
  ),
  ScreenState(
    'screen_help_now_step_done',
    (_) => withData(helpedChat(), const HelpScreen('chat-bank')),
    approved: '06b_help_now_step_done',
    act: (tester) => tester.tap(find.bySemanticsLabel(Texts.stepDone(1))),
  ),
  ScreenState(
    'screen_help_now_two_things',
    (_) => withData(
      helpedChat(const [
        HelpItem(action: null, objectType: ObjectType.pin),
        HelpItem(action: null, objectType: ObjectType.card),
      ]),
      const HelpScreen('chat-bank'),
    ),
  ),
  ScreenState(
    'screen_chat_menu',
    (_) =>
        withData(chatOfThePicture(), const _OnRoute(ChatScreen('chat-bank'))),
    act: (tester) => tester.tap(find.bySemanticsLabel(Texts.more)),
  ),
  ScreenState(
    'screen_chat_pilot',
    (_) => ProviderScope(
      overrides: [
        pilotProvider.overrideWithValue(true),
        clockProvider.overrideWithValue(() => pictureTime),
        storeProvider.overrideWith(() => StillStore(chatOfThePicture())),
      ],
      child: const ChatScreen('chat-bank'),
    ),
  ),
  ..._comes(
    'chats',
    (data) => _inFrame(EdrakTab.chats, data, const ChatsPage()),
  ),
  ..._comes(
    'calls',
    (data) => _inFrame(EdrakTab.calls, data, const CallsPage()),
  ),
  ..._comes('new_chat', (data) => withData(data, const PeoplePage())),
  ..._comes('blocked', (data) => withData(data, const BlockedPage())),
  ..._comes(
    'missed_scam_chats',
    (data) => withData(data, const MissedScamChatsPage()),
  ),
  ..._comes('person', (data) => withData(data, const PersonPage('omar'))),
  ScreenState(
    'screen_calls_offline',
    (_) => _inFrame(
      EdrakTab.calls,
      callsOfThePicture.copyWith(online: false),
      const CallsPage(),
    ),
  ),
  ScreenState(
    'screen_blocked_empty',
    (_) => withData(const StoreData(loaded: true), const BlockedPage()),
  ),
  ScreenState(
    'screen_missed_scam_chats_empty',
    (_) => withData(const StoreData(loaded: true), const MissedScamChatsPage()),
  ),
  ScreenState(
    'screen_chat_empty',
    (_) => withData(
      _someContacts.copyWith(
        chats: {'c': const Chat('c').copyWith(accountId: 'mona')},
      ),
      const ChatScreen('c'),
    ),
  ),
  ScreenState('screen_call_offline', (_) {
    final data = callOfThePicture();
    return withData(
      data.copyWith(
        online: false,
        call: () => data.call!.copyWith(state: CallState.ended, offline: true),
      ),
      const CallScreen(),
    );
  }),
  ScreenState(
    'screen_welcome_slow',
    (_) =>
        const WelcomeScreen(onGoogle: _nothing, onEmail: _nothing, busy: true),
  ),
  ..._asks('sign_in', const SignInPage(), (tester) async {
    await _type(tester, 'nour@mail.example');
    await _press(tester, Texts.sendCode);
  }),
  ..._asks('consent', const JoinPage(), (tester) async {
    for (final row in [Texts.adult, Texts.mayCheck]) {
      await _press(tester, row);
    }
    await _press(tester, Texts.agree);
  }),
  ..._asks('name', const JoinPage(agreed: true), (tester) async {
    await _type(tester, 'Nour Hassan');
    await _press(tester, Texts.continueOn);
  }),
  ..._asks('new_chat_opens', const PeoplePage(), (tester) async {
    await _press(tester, 'Mona Adel');
  }),
  ..._asks('add', const AddPersonPage(), (tester) async {
    await _type(tester, 'mona@mail.example');
    await _press(tester, Texts.find);
  }),
  ..._asks('person_asks', const PersonPage('mona'), (tester) async {
    await _press(tester, Texts.message);
  }),
  ..._asks('blocked_asks', const BlockedPage(), (tester) async {
    await _press(tester, Texts.unblock);
  }),
  ..._asks('profile_asks', const ProfilePage(), (tester) async {
    await tester.enterText(find.byType(EditableText).first, 'Nour');
    await tester.pump();
    await _press(tester, Texts.save);
  }),
  ..._asks('report_asks', const ReportPage('mona'), (tester) async {
    await _press(tester, Texts.reasonScam);
    await _press(tester, Texts.send);
  }),
  ..._asks(
    'missed_scam_asks',
    const MissedScamPage('chat-bank', eventId: 'e4'),
    (tester) => _press(tester, Texts.send),
    data: chatOfThePicture(),
  ),
  ..._asks('test_payment_asks', const TestPaymentPage('c'), (tester) async {
    await tester.enterText(find.byType(EditableText).first, '500');
    await tester.pump();
    await _press(tester, Texts.pay);
  }),
  ScreenState(
    'screen_worst_chats',
    (_) => _inFrame(
      EdrakTab.chats,
      allWorst(chatsOfThePicture),
      const ChatsPage(),
    ),
  ),
  ScreenState(
    'screen_worst_calls',
    (_) => _inFrame(
      EdrakTab.calls,
      allWorst(callsOfThePicture),
      const CallsPage(),
    ),
  ),
  for (final worst in Worst.values) ...[
    ScreenState(
      'screen_worst_chat_${worst.name}',
      (_) => withData(
        worst.putIn(
          warnedChat().copyWith(
            chats: {
              'chat-bank': warnedChat().chats['chat-bank']!.copyWith(
                lines: [
                  for (final (i, words) in [
                    worst.message.substring(0, min(160, worst.message.length)),
                    worst.message.substring(0, min(40, worst.message.length)),
                  ].indexed)
                    line(i + 1, ago(minute: 39 + i), words, mine: i == 1),
                ],
                facts: {},
              ),
            },
          ),
          messages: false,
        ),
        const ChatScreen('chat-bank'),
      ),
    ),
    ScreenState(
      'screen_worst_call_${worst.name}',
      (_) => withData(worst.putIn(warnedCall()), const CallScreen()),
    ),
    ScreenState(
      'screen_worst_person_${worst.name}',
      (_) => withData(worst.putIn(_someContacts), const PersonPage('bank')),
    ),
  ],
  ScreenState('screen_update', (_) => const UpdatePage()),
  for (final why in SignedOutWhy.values)
    ScreenState('screen_signed_out_${why.name}', (_) => SignedOutPage(why)),
  ScreenState(
    'screen_test_payment',
    (_) => _join(const TestPaymentPage('chat-bank')),
    act: (tester) => tester.enterText(find.byType(EditableText).first, '500'),
  ),
  ScreenState(
    'screen_report',
    (_) => withData(
      chatOfThePicture(),
      ReportPage(chatOfThePicture().chats['chat-bank']!.accountId!),
    ),
    act: (tester) => tester.tap(find.text(Texts.reasonFake)),
  ),
  ScreenState(
    'screen_missed_scam',
    (_) => withData(chatOfThePicture(), const MissedScamPage('chat-bank')),
  ),
  ScreenState(
    'screen_missed_scam_chats',
    (_) => withData(chatsOfThePicture, const MissedScamChatsPage()),
  ),
  for (final (name, draft) in [
    ('recording', const NoteDraft('chat-bank', length: Duration(seconds: 7))),
    (
      'recorded',
      NoteDraft(
        'chat-bank',
        length: const Duration(seconds: 42),
        sound: Uint8List(0),
      ),
    ),
  ])
    ScreenState(
      'screen_chat_$name',
      (_) => ProviderScope(
        overrides: [
          storeProvider.overrideWith(() => StillStore(chatOfThePicture())),
          clockProvider.overrideWithValue(() => pictureTime),
          noteRecorderProvider.overrideWith(() => _StillRecorder(draft)),
        ],
        child: const ChatScreen('chat-bank'),
      ),
    ),
  for (final risk in [null, ...LinkRisk.values])
    ScreenState(
      'screen_link_${risk?.name ?? 'unknown'}',
      (_) => withData(linkChat(risk), const _OnRoute(ChatScreen('chat-bank'))),
      act: (tester) async {
        final chat = linkChat(risk).chats['chat-bank']!;
        showLinkSheet(
          tester.element(find.byType(ChatScreen)),
          chatId: chat.id,
          lineId: chat.lines.last.id,
          link: linksOf(chat, chat.lines.last).single,
        ).ignore();
      },
    ),
  ScreenState(
    'screen_details',
    (_) => withData(warnedChat(), const _OnRoute(ChatScreen('chat-bank'))),
    act: (tester) => tester.tap(find.text("Don't share the code")),
  ),
  ScreenState(
    'screen_call_rings',
    (_) => withData(
      callOfThePicture(
        change: (_) => const CurrentCall(
          number: 1,
          callId: 'call',
          conversationId: 'chat-bank',
          incoming: true,
          state: CallState.ringing,
        ),
      ),
      const CallScreen(),
    ),
  ),
  ScreenState(
    'screen_call_notice',
    (_) => withData(
      callOfThePicture(
        change: (_) => const CurrentCall(
          number: 1,
          callId: 'call',
          conversationId: 'chat-bank',
          incoming: true,
          state: CallState.answered,
        ),
      ),
      const CallScreen(),
    ),
  ),
  ScreenState(
    'screen_call_notice_not_checked',
    (_) => withData(
      callOfThePicture(
        calls: PartState.basic,
        change: (_) => const CurrentCall(
          number: 1,
          callId: 'call',
          conversationId: 'chat-bank',
          incoming: true,
          state: CallState.answered,
        ),
      ),
      const CallScreen(),
    ),
  ),
  ScreenState(
    'screen_call_reconnecting',
    (_) => withData(
      callOfThePicture(change: (call) => call.copyWith(reconnecting: true))
          .copyWith(online: false),
      const CallScreen(),
    ),
  ),
  ScreenState(
    'screen_call_notice_again',
    (_) => withData(
      callOfThePicture(change: (call) => call.copyWith(noticeAgain: true)),
      const CallScreen(),
    ),
  ),
  ScreenState(
    'screen_call_not_checked',
    (_) => withData(
      callOfThePicture(
        calls: PartState.basic,
        change: (call) => call.copyWith(muted: true),
      ),
      const CallScreen(),
    ),
  ),
  ScreenState(
    'screen_call_behind_chat',
    (_) => withData(callOfThePicture(), const ChatScreen('chat-bank')),
  ),
  ScreenState(
    'screen_calls',
    (_) => _inFrame(EdrakTab.calls, callsOfThePicture, const CallsPage()),
    approved: '02c_calls',
  ),
  ScreenState(
    'screen_calls_empty',
    (_) => _inFrame(
      EdrakTab.calls,
      const StoreData(loaded: true, online: true, me: me),
      const CallsPage(),
    ),
  ),
];
