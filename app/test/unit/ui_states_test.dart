import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../goldens/screens.dart';

/// `docs/ui_states.md` and the pictures say the same (task 3.1).
void main() {
  final names = RegExp('`(screen_[A-Za-z_]+)`')
      .allMatches(File('../docs/ui_states.md').readAsStringSync())
      .map((match) => match[1]!)
      .toSet();
  final pictures = {for (final state in screenStates) state.name};

  test('every picture in the checklist exists', () {
    expect(names.difference(pictures), isEmpty);
  });

  test('every picture of a page is in the checklist', () {
    expect(pictures.difference(names), isEmpty);
  });
}
