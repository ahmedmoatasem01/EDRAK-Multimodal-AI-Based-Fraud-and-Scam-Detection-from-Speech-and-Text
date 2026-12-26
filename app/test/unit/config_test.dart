import 'package:flutter_test/flutter_test.dart';

import 'package:edrak/config.dart';

void main() {
  test('only an address with TLS counts as private', () {
    for (final good in ['https://edrak.example', 'wss://calls.example']) {
      expect(Config.hasTls(good), isTrue, reason: good);
    }
    for (final bad in [
      '',
      'http://edrak.example',
      'ws://calls.example',
      'edrak.example',
      'https.example',
      'http://https://edrak.example',
    ]) {
      expect(Config.hasTls(bad), isFalse, reason: bad);
    }
  });
}
