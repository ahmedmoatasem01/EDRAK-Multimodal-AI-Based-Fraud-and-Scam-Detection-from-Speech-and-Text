import 'dart:io';

import 'package:edrak/texts.dart';
import 'package:flutter_test/flutter_test.dart';

/// Task 7.4: a closed app rings with texts that the Android part holds itself. They are copies.
void main() {
  test('the texts of the Android part are those of the app', () {
    final file = File(
      'packages/edrak_calls/android/src/main/res/values/strings.xml',
    );
    final found = RegExp('<string name="(.+?)">(.+?)</string>')
        .allMatches(file.readAsStringSync());
    expect(
      {for (final one in found) one[1]: one[2]},
      {
        'edrak_push_call': Texts.pushCall,
        'edrak_not_in_contacts': Texts.notInContacts,
        'edrak_calls': Texts.calls,
        'edrak_running_call': Texts.runningCall,
      },
    );
  });
}
