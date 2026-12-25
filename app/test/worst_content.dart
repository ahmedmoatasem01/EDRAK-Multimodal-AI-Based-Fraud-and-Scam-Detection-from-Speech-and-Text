import 'package:edrak/data/local/store_data.dart';
import 'package:edrak/data/models/rest.dart';

String _fill(String part, int length) =>
    (part * (length ~/ part.length + 1)).substring(0, length).trim();

/// The longest and strangest names and messages that can come. A name has at most 80 letters, a message 4,000.
enum Worst {
  long,
  unbroken,
  none,
  letter,
  arabic,
  mixed;

  String get name80 => switch (this) {
    long => _fill('Abdelrahman Mohamed ', 80),
    unbroken => 'W' * 80,
    none => '',
    letter => 'M',
    arabic => _fill('عبد الرحمن محمد ', 80),
    mixed => _fill('محمد Mohamed (الشغل 2) ', 80),
  };

  String get message => switch (this) {
    long => _fill('Please send the number again. ', 4000),
    unbroken => 'W' * 4000,
    none || letter => '.',
    arabic => _fill('من فضلك ابعت الرقم تاني، بسرعة! ', 4000),
    mixed => _fill('ابعت الـ code بتاع Horizon Bank (6 أرقام) now! ', 4000),
  };

  /// Everybody in [data] gets the name. With [messages] every message gets the text, except where a warning marked words in it.
  StoreData putIn(StoreData data, {bool messages = true}) {
    final me = data.me;
    return data.copyWith(
      me: me == null
          ? null
          : Profile(
              accountId: me.accountId,
              displayName: name80,
              verifiedBusiness: me.verifiedBusiness,
              status: me.status,
              consentVersion: me.consentVersion,
            ),
      people: {
        for (final one in data.people.values)
          one.accountId: Contact(
            accountId: one.accountId,
            displayName: name80,
            savedName: one.savedName == null ? null : name80,
            verifiedBusiness: one.verifiedBusiness,
            officialDomains: one.officialDomains,
            blocked: one.blocked,
            conversationId: one.conversationId,
          ),
      },
      chats: {
        for (final chat in data.chats.values)
          chat.id: chat.copyWith(
            lines: [
              for (final line in chat.lines)
                if (!messages ||
                    line.text == null ||
                    (chat.facts[line.eventId]?.marks ?? const []).isNotEmpty ||
                    (chat.facts[line.eventId]?.links ?? const []).isNotEmpty)
                  line
                else
                  ChatLine(
                    id: line.id,
                    mine: line.mine,
                    at: line.at,
                    eventId: line.eventId,
                    seq: line.seq,
                    text: message,
                    state: line.state,
                  ),
            ],
          ),
      },
    );
  }
}

/// Everybody in [data] has another kind of name and of message.
StoreData allWorst(StoreData data) {
  final kinds = {for (final worst in Worst.values) worst: worst.putIn(data)};
  Worst of(int i) => Worst.values[i % Worst.values.length];
  return data.copyWith(
    people: {
      for (final (i, id) in data.people.keys.indexed)
        id: kinds[of(i)]!.people[id]!,
    },
    chats: {
      for (final (i, id) in data.chats.keys.indexed)
        id: kinds[of(i)]!.chats[id]!,
    },
  );
}
