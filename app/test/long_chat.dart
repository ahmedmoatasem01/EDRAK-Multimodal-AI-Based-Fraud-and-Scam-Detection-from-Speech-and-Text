import 'package:edrak/data/local/store_data.dart';
import 'package:edrak/data/models/decision.dart';
import 'package:edrak/data/models/values.dart';

import 'picture_data.dart';

const _said = [
  'Are you coming?',
  'I am on my way, the bus is late again. Wait for me at the door, please.',
  'من فضلك ابعت الرقم تاني، بسرعة!',
  'See https://mail.example/photos for the pictures of last week',
  'ok 👍',
  'ابعت الـ code بتاع Horizon Bank now',
  'Send me the 6 digit code we just sent you, quickly.',
];

/// Message number [seq] of a long chat, with everything a message can have.
ChatLine longLine(int seq, DateTime last, int count) => line(
  seq,
  last.subtract(Duration(minutes: 7 * (count - seq))),
  seq % 25 == 0 ? null : _said[seq % _said.length],
  mine: seq % 3 == 0,
  note: seq % 25 == 0 ? 14 : null,
);

/// What the server decided about it.
Decision longFact(int seq) => warning(
  seq: seq,
  event: 'e$seq',
  level: seq % 40 == 6 ? Level.caution : Level.safe,
  template: 'caution:early_tip',
  facts: const {'claims_to_be': 'a bank'},
  marks: [
    if (seq % _said.length == 6 && seq % 25 != 0)
      Mark(eventId: 'e$seq', start: 12, end: 24),
  ],
  links: const [],
);

/// A chat of [count] messages, each of them checked (task 3.5).
StoreData longChat([int count = 5000]) {
  final base = chatOfThePicture();
  return base.copyWith(
    chats: {
      'chat-bank': Chat(
        'chat-bank',
        accountId: 'bank',
        lines: [
          for (var seq = 1; seq <= count; seq++)
            longLine(seq, ago(minute: 41), count),
        ],
        facts: {for (var seq = 1; seq <= count; seq++) 'e$seq': longFact(seq)},
        current: warning(seq: count + 1, event: 'e$count'),
        readUpTo: count,
        seenUpTo: count,
      ),
    },
  );
}
