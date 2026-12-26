import 'package:flutter/painting.dart';

import 'package:edrak/data/models/decision.dart';
import 'package:edrak/data/models/values.dart';

/// "Looks like a code" of rule R10: the phone decides it itself, before anything is sent.

const _guarded = {
  ObjectType.otp,
  ObjectType.pin,
  ObjectType.accessId,
  ObjectType.card,
};

/// Somebody in this chat wants a code, a PIN, an access ID or a card, and it was not sent yet.
bool wantsCode(Decision? decision) =>
    decision?.slots.any(
      (slot) =>
          _guarded.contains(slot.objectType) &&
          slot.status == 'pending' &&
          slot.level.index >= Level.caution.index,
    ) ??
    false;

// Also the digits of Arabic and Persian keyboards. Spaces and dashes of any kind may stand between them.
const _digit = '[0-9\u0660-\u0669\u06F0-\u06F9]';
final _run = RegExp('$_digit(?:[\\s\\-\u2010-\u2015]*$_digit)*');
final _one = RegExp(_digit);

/// The places in [text] with 4 to 19 digits in a row.
List<TextRange> codesIn(String text) => [
  for (final match in _run.allMatches(text))
    if (_one.allMatches(match[0]!).length case >= 4 && <= 19)
      TextRange(start: match.start, end: match.end),
];
