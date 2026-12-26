import 'package:edrak/data/local/store_data.dart';
import 'package:edrak/data/models/decision.dart';
import 'package:edrak/data/models/values.dart';
import 'package:edrak/features/protection/warning_texts.dart';

/// One thing in the list of a chat.
sealed class ChatEntry {
  const ChatEntry();

  /// Stays the same while the list grows.
  String get key;
}

class DayEntry extends ChatEntry {
  const DayEntry(this.day);

  final DateTime day;

  @override
  String get key {
    final date = day.toLocal();
    return 'day ${date.year}-${date.month}-${date.day}';
  }
}

class LineEntry extends ChatEntry {
  const LineEntry(this.line);

  final ChatLine line;

  @override
  String get key => 'line ${line.id}';
}

/// A caution, under the message it came with.
class CautionEntry extends ChatEntry {
  const CautionEntry(this.text, this.decision);

  final String text;
  final Decision decision;

  @override
  String get key => 'caution ${decision.cardId}';
}

class TypingEntry extends ChatEntry {
  const TypingEntry();

  @override
  String get key => 'typing';
}

/// What the list of a chat shows, from the oldest to the newest.
List<ChatEntry> entriesOf(Chat chat) {
  final entries = <ChatEntry>[];
  // The next midnight. To ask for the day of each of 5,000 messages takes longer than a frame.
  DateTime? tomorrow;
  Decision? said;
  for (final line in chat.lines) {
    // A phone with a wrong clock can send an older time later. The day never goes back.
    if (tomorrow == null || !line.at.isBefore(tomorrow)) {
      entries.add(DayEntry(line.at));
      final day = line.at.toLocal();
      tomorrow = DateTime(day.year, day.month, day.day + 1);
    }
    entries.add(LineEntry(line));
    final decision = chat.facts[line.eventId];
    if (decision == null) continue;
    _addCaution(entries, decision, said);
    said = decision;
  }
  // Time or feedback can bring a caution without a message.
  final current = chat.current;
  if (current != null) _addCaution(entries, current, said);
  if (chat.typing) entries.add(const TypingEntry());
  return entries;
}

/// Finds the place of a key. Most often it is asked for the newest ones; only for the others all keys are written down.
int? Function(String key) placesOf(List<ChatEntry> entries) {
  late final all = {
    for (final (place, entry) in entries.indexed) entry.key: place,
  };
  return (key) {
    for (var i = entries.length - 1; i >= 0 && i > entries.length - 40; i--) {
      if (entries[i].key == key) return i;
    }
    return all[key];
  };
}

void _addCaution(List<ChatEntry> entries, Decision decision, Decision? said) {
  // Asked first: to build the texts of 5,000 decisions takes longer than a frame.
  if (decision.level != Level.caution) return;
  // The same caution under every message would be noise.
  if (said != null && saysTheSame(said, decision)) return;
  final text = cautionText(decision.reason);
  if (text != null) entries.add(CautionEntry(text, decision));
}
