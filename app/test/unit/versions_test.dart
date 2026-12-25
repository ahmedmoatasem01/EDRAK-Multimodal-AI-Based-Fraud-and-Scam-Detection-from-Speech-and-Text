import 'package:edrak/data/models/rest.dart';
import 'package:edrak/data/models/parts.dart';
import 'package:edrak/features/system/versions.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  ServerConfig server(String needed, {int protocol = 1}) => ServerConfig(
    minAppVersion: needed,
    protocol: protocol,
    parts: const Parts(),
  );

  test('numbers are compared, not letters', () {
    for (final (mine, needed, old) in [
      ('0.1.0', '0.1.0', false),
      ('0.9.0', '0.10.0', true),
      ('0.10.0', '0.9.0', false),
      ('1.0.0', '0.9.9', false),
      ('1.2.3', '1.2.4', true),
      ('1.2.4+7', '1.2.4', false),
      ('1.2.3-pilot', '1.2.4', true),
    ]) {
      expect(isTooOld(mine, server(needed)), old, reason: '$mine, $needed');
    }
  });

  test('what nobody knows shuts nobody out', () {
    expect(isTooOld('0.1.0', null), isFalse);
    expect(isTooOld(null, server('9.0.0')), isFalse);
    expect(isTooOld('0.1.0', server('soon')), isFalse);
  });

  test('a newer protocol needs a newer app', () {
    expect(isTooOld('9.0.0', server('0.1.0', protocol: 2)), isTrue);
  });
}
