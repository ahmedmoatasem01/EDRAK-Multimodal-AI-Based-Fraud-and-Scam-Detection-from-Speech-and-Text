import 'dart:math';

import 'package:edrak/design/tokens.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

typedef _C = EdrakColours;

/// Every colour of a text on what is behind it: at least 4.5 to 1 (task 3.3).
void main() {
  final pairs = <String, (Color, Color, Color)>{
    'text': (_C.ink, _C.ground, _C.ground),
    'second text': (_C.ink2, _C.ground, _C.ground),
    'third text': (_C.ink3, _C.ground, _C.ground),
    'hint in a field': (_C.ink3, _C.field, _C.ground),
    'button that is off': (_C.ink3, _C.btnSoft, _C.ground),
    'filter': (_C.chipInk, _C.btnSoft, _C.ground),
    'day': (_C.ink2, _C.dayBg, _C.bgChat),
    'their message': (_C.inInk, _C.inBg, _C.bgChat),
    'time of their message': (_C.inMeta, _C.inBg, _C.bgChat),
    'my message': (_C.ownInk, _C.ownBg, _C.bgChat),
    'time of my message': (_C.ownMeta, _C.ownBg, _C.bgChat),
    'marked words': (_C.markInk, _C.inBg, _C.bgChat),
    'not sent': (_C.warnText, _C.bgChat, _C.ground),
    'unknown person': (_C.avUnknownInk, _C.avUnknown, _C.ground),
    'lightest picture': (_C.avInk, _C.av4, _C.ground),
    'tab': (_C.tabInk, _C.glass, _C.ground),
    'caution': (_C.cautionText, _C.head, _C.bgChat),
    'caution note': (_C.cautionNoteInk, _C.cautionBg, _C.bgChat),
    'code hint': (_C.hintInk, _C.wpill, _C.bgChat),
    'hidden warning': (_C.wpillInk, _C.wpill, _C.bgChat),
    'warning': (_C.wcardInk, _C.wcard, _C.ground),
    'second line of a warning': (_C.wcardInk2, _C.wcard, _C.ground),
    'second button of a warning': (_C.wbtn2Ink, _C.wbtn2, _C.ground),
    'warning in a call': (_C.cwCardInk2, _C.cwCard, _C.ground),
    'second button in a call': (_C.cwBtn2Ink, _C.cwBtn2, _C.ground),
    'Help now': (_C.helpInk2, _C.bgHelp, _C.ground),
    'step': (_C.helpInk, _C.helpRow, _C.bgHelp),
    'step to do now': (_C.helpCurInk, _C.helpCur, _C.bgHelp),
    'call button of a step': (_C.helpCtaInk, _C.helpCta, _C.bgHelp),
    'protection': (_C.heroInk, _C.hero, _C.ground),
    'part of the protection': (_C.heroChipInk, _C.heroChip, _C.hero),
  };
  for (final MapEntry(key: name, value: (text, ground, under))
      in pairs.entries) {
    test(name, () {
      final behind = Color.alphaBlend(ground, under);
      final a = Color.alphaBlend(text, behind).computeLuminance();
      final b = behind.computeLuminance();
      expect((max(a, b) + .05) / (min(a, b) + .05), greaterThanOrEqualTo(4.5));
    });
  }
}
