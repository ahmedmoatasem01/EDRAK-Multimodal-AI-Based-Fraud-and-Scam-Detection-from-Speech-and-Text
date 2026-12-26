import 'package:flutter/widgets.dart';

import 'package:edrak/texts.dart';

/// "9:41", in the way the phone is set.
String clockTime(BuildContext context, DateTime at) {
  final time = at.toLocal();
  final minutes = '${time.minute}'.padLeft(2, '0');
  if (MediaQuery.alwaysUse24HourFormatOf(context)) {
    return '${time.hour}:$minutes';
  }
  final hour = time.hour % 12 == 0 ? 12 : time.hour % 12;
  return '$hour:$minutes ${time.hour < 12 ? Texts.am : Texts.pm}';
}

/// How many nights lie between the two.
int daysBetween(DateTime at, DateTime now) {
  final a = at.toLocal();
  final b = now.toLocal();
  return DateTime.utc(
    b.year,
    b.month,
    b.day,
  ).difference(DateTime.utc(a.year, a.month, a.day)).inDays;
}

/// The time today, "Yesterday", the day of the week, or the date.
String listTime(BuildContext context, DateTime at, DateTime now) =>
    daysBetween(at, now) <= 0 ? clockTime(context, at) : dayName(at, now);

String dayName(DateTime at, DateTime now) {
  final day = at.toLocal();
  return switch (daysBetween(at, now)) {
    <= 0 => Texts.today,
    1 => Texts.yesterday,
    < 7 => Texts.weekdays[day.weekday - 1],
    _ when day.year == now.toLocal().year =>
      '${day.day} ${Texts.months[day.month - 1]}',
    _ => '${day.day} ${Texts.months[day.month - 1]} ${day.year}',
  };
}

/// "0:42"
String lengthOf(num seconds) {
  final whole = seconds.round();
  return '${whole ~/ 60}:${'${whole % 60}'.padLeft(2, '0')}';
}
