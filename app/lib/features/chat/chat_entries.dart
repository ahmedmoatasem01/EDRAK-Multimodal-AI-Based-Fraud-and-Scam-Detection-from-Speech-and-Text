import 'package:edrak/data/local/store_data.dart';
import 'package:edrak/data/models/decision.dart';
import 'package:edrak/data/models/values.dart';
import 'package:edrak/features/protection/warning_texts.dart';
import 'package:edrak/features/shell/times.dart';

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
  DateTime? before;
  Decision? said;
  for (final line in chat.lines) {
    // A phone with a wrong clock can send an older time later. The day never goes back.
    if (before == null || daysBetween(before, line.at) > 0) {
      entries.add(DayEntry(line.at));
      before = line.at;
    }
    entries.add(LineEntry(line));
    final decision = chat.facts[line.eventId];
    if (decision == null) continue;
    // The same caution under every message would be noise.
    if (said == null || !saysTheSame(said, decision)) {
      _addCaution(entries, decision);
    }
    said = decision;
  }
  // Time or feedback can bring a caution without a message.
  final current = chat.current;
  if (current != null && (said == null || !saysTheSame(said, current))) {
    _addCaution(entries, current);
  }
  if (chat.typing) entries.add(const TypingEntry());
  return entries;
}

void _addCaution(List<ChatEntry> entries, Decision decision) {
  final text = decision.level == Level.caution
      ? cautionText(decision.reason)
      : null;
  if (text != null) entries.add(CautionEntry(text, decision));
}
