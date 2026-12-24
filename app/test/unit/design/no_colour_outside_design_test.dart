import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Colours come only from `lib/design` (task 1.1).
final _colour = RegExp(
  r'\bColor\s*\(' // Color(0xFF000000)
  r'|\bColor\.(?:from|fromARGB|fromRGBO)\b'
  r'|\b(?:HSLColor|HSVColor|ColorSwatch|MaterialColor|MaterialAccentColor|ColorScheme)\b'
  r'|\b(?:Colors|CupertinoColors|SystemColor)\.\w'
  r'|\b0x[0-9A-Fa-f]{8}\b'
  r'''|['"]#[0-9A-Fa-f]{3,8}['"]''',
);

void main() {
  test('no colour is written outside lib/design', () {
    final files = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .map((f) => (f, f.path.replaceAll(r'\', '/')))
        .toList();
    final outside = files.where((f) => !f.$2.startsWith('lib/design/'));
    expect(outside, isNotEmpty);
    expect([
      for (final (file, path) in outside)
        for (final (number, line) in file.readAsLinesSync().indexed)
          if (_colour.hasMatch(line)) '$path:${number + 1}: ${line.trim()}',
    ], isEmpty);
  });

  test('the search finds every way to write a colour', () {
    for (final line in [
      'color: const Color(0xFF123456),',
      'Color.fromRGBO(1, 2, 3, 1)',
      'Color.fromARGB(1, 2, 3, 4)',
      'Color.from(alpha: 1, red: 1, green: 0, blue: 0)',
      'color: Colors.red,',
      'CupertinoColors.systemRed',
      'HSLColor.fromAHSL(1, 0, 0, 0)',
      'ColorScheme.fromSeed(seedColor: seed)',
      'const red = 0xFFFF0000;',
      "parse('#FF0000')",
    ]) {
      expect(_colour.hasMatch(line), isTrue, reason: line);
    }
    for (final line in [
      'color: EdrakColours.ink,',
      'final Color color;',
      'Color pick(int index) => EdrakColours.av1;',
    ]) {
      expect(_colour.hasMatch(line), isFalse, reason: line);
    }
  });
}
