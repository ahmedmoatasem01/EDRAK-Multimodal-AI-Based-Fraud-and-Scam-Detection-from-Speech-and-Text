import 'package:edrak/data/local/store_data.dart';
import 'package:edrak/design/widgets/footer.dart';
import 'package:edrak/features/calls/calls_page.dart';
import 'package:edrak/features/chat/chat_screen.dart';
import 'package:edrak/features/chats/chats_page.dart';
import 'package:edrak/features/shell/shell_screen.dart';
import 'package:edrak/features/welcome/welcome_screen.dart';
import 'package:flutter/widgets.dart';

import '../picture_data.dart';
import '../still_store.dart';

/// A whole page in one state. [approved] is its picture in `design/ui_handoff/screens`, if it has one.
class ScreenState {
  const ScreenState(this.name, this.builder, {this.approved});

  final String name;
  final WidgetBuilder builder;
  final String? approved;
}

void _nothing() {}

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
    'screen_calls',
    (_) => _inFrame(
      EdrakTab.calls,
      const StoreData(loaded: true, online: true, me: me),
      const CallsPage(),
    ),
    approved: '02c_calls',
  ),
];
