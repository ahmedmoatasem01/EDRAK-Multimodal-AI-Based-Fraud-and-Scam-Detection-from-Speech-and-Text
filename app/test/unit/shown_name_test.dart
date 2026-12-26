import 'package:edrak/data/local/store_data.dart';
import 'package:edrak/design/widgets/avatar.dart';
import 'package:edrak/texts.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a name that looks like nothing says so', () {
    for (final name in ['', '   ', '\n', '\u200B\u200D', '\u3164', '\u202E']) {
      expect(shownName(name), Texts.noName, reason: '${name.codeUnits}');
    }
    expect(initialsOf(Texts.noName), '?');
  });

  test('a name cannot be turned around or broken into lines', () {
    expect(shownName('\u202EknaB noziroH'), 'knaB noziroH');
    expect(shownName('Horizon\nBank\t 1'), 'Horizon Bank 1');
  });

  test('other names stay as they are', () {
    for (final name in [
      'Mona Adel',
      'م',
      'سارة محمود',
      '👩‍👧',
      "O'Neil (2)",
    ]) {
      expect(shownName(name), name);
    }
  });
}
