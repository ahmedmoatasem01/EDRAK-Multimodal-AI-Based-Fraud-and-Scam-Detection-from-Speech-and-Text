import 'dart:io';

import 'package:edrak/texts.dart';
import 'package:flutter_test/flutter_test.dart';

/// Tasks 7.4 and 7.5: a closed app rings with texts that the native parts hold themselves. They are copies.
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
        'edrak_messages': Texts.pushChannel,
      },
    );
  });

  test('the texts of the iPhone part are those of the app', () {
    final swift = File(
      'packages/edrak_calls/ios/edrak_calls/Sources/edrak_calls/Names.swift',
    ).readAsStringSync();
    expect(swift, contains('static let nobody = "${Texts.pushCall}"'));
    expect(swift, contains('"${Texts.callerNotSaved(r'\(name)')}"'));
  });
}
