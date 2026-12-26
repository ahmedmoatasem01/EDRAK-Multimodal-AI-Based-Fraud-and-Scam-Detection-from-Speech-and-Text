import 'package:flutter_test/flutter_test.dart';

import '../goldens/screens.dart';
import '../still_store.dart';
import '../worst_content.dart';
import 'small_phone.dart';

const _withNames = [
  'chats',
  'calls',
  'new_chat',
  'person_business',
  'person_unknown',
  'profile',
  'blocked',
  'chat',
  'chat_warning',
  'chat_blocked',
  'chat_blocked_later',
  'chat_states',
  'chat_menu',
  'call',
  'call_warning',
  'call_rings',
  'call_notice',
  'call_behind_chat',
  'shield',
  'help_now',
  'details',
  'report',
  'missed_scam',
  'missed_scam_chats',
  'link_high',
];

/// The pages with names and messages, with the worst of both, on the smallest phone (task 3.2).
void main() {
  tearDown(() => contentOfPictures = (data) => data);

  for (final name in _withNames) {
    final state = screenStates.singleWhere(
      (state) => state.name == 'screen_$name',
    );
    for (final worst in Worst.values) {
      testWidgets('$name, ${worst.name}', (tester) async {
        contentOfPictures = (data) => worst.putIn(data);
        await showOnPhone(tester, state);
      });
    }
  }
}
