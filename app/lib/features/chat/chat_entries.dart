import 'package:edrak/data/local/store_data.dart';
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

class TypingEntry extends ChatEntry {
  const TypingEntry();

  @override
  String get key => 'typing';
}

/// What the list of a chat shows, from the oldest to the newest.
List<ChatEntry> entriesOf(Chat chat) {
  final entries = <ChatEntry>[];
  DateTime? before;
  for (final line in chat.lines) {
    // A phone with a wrong clock can send an older time later. The day never goes back.
    if (before == null || daysBetween(before, line.at) > 0) {
      entries.add(DayEntry(line.at));
      before = line.at;
    }
    entries.add(LineEntry(line));
  }
  if (chat.typing) entries.add(const TypingEntry());
  return entries;
}
