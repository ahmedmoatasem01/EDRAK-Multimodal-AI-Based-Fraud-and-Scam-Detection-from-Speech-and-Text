import 'dart:convert';
import 'dart:io';

import 'package:edrak/design/motion.dart';
import 'package:edrak/design/tokens.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'token_table.dart';

/// Compares the Dart values with the approved file (task 1.1).
void main() {
  final tokens = _map(
    jsonDecode(File('../design/ui_handoff/tokens.json').readAsStringSync()),
  );
  final colours = _map(tokens['colour']);

  group('colours', () {
    // Not one plain colour. Each is checked below.
    final others = <String, void Function(String css)>{
      'av-unknown-edge': (css) => expect(
        [EdrakColours.avUnknownEdgeWidth, EdrakColours.avUnknownEdge],
        [_numbers(css).first, _colours(css).single],
      ),
      'mark-line': (css) =>
          expect(_colours(css), everyElement(EdrakColours.markLine)),
      'glow': (css) => _expectGlow(EdrakGlows.calm, css),
      'cw-glow': (css) => _expectGlow(EdrakGlows.warning, css),
      'glass-shadow': (css) {
        final [outer, inner] = css.split(',inset ');
        _expectShadow(EdrakShadows.glass, outer);
        expect(inner, startsWith('0 1px 0 rgba'));
        expect(_colours(inner).single, EdrakShadows.glassInnerTop);
      },
      'wcard-shadow': (css) => _expectShadow(EdrakShadows.warningCard, css),
      'cw-card-shadow': (css) =>
          _expectShadow(EdrakShadows.callWarningCard, css),
      'help-halo': (css) => _expectShadow(EdrakShadows.helpHalo, css),
      'logo-shadow': (css) => _expectShadow(
        EdrakShadows.logo,
        css.substring('drop-shadow('.length, css.length - 1),
      ),
      'logo-glow-op': (css) => expect(EdrakOpacity.logoGlow, double.parse(css)),
      'logo-halo-op': (css) => expect(EdrakOpacity.logoHalo, double.parse(css)),
      // The approved look has nothing here, so there is no value in Dart.
      'dot-glow': (css) => expect(css, 'none'),
      'chat-glow': (css) => expect(css, 'none'),
      'flag-glow': (css) => expect(css, '0 0 0 0 transparent'),
    };

    test('every name of the file has a value, and no value is extra', () {
      expect({...colourTable.keys, ...others.keys}, colours.keys.toSet());
      expect(
        colourTable.keys.toSet().intersection(others.keys.toSet()),
        isEmpty,
      );
    });

    for (final MapEntry(:key, :value) in colourTable.entries) {
      test(key, () => expect(value, _colour(colours[key] as String)));
    }
    for (final MapEntry(:key, :value) in others.entries) {
      test(key, () => value(colours[key] as String));
    }
  });

  test('each line of the table names the right field', () {
    final source = File('test/unit/design/token_table.dart').readAsStringSync();
    final lines = RegExp(r"'([^']+)':\s*Edrak(?:Colours|Type|Motions)\.(\w+)")
        .allMatches(source)
        .toList();
    expect(
      lines,
      hasLength(colourTable.length + typeTable.length + motionTable.length),
    );
    for (final line in lines) {
      expect(line[2], _camel(line[1]!));
    }
  });

  test('type', () {
    final type = _map(tokens['type']);
    final names = <String>{};
    for (final MapEntry(key: name, :value) in _map(type['styles']).entries) {
      final style = _map(value);
      final size = style['size'] as num;
      for (final weight in style['weight'] as List) {
        names.add('$name $weight');
        final ours = typeTable['$name $weight']!;
        expect(ours.fontFamily, type['family'], reason: name);
        expect(ours.fontSize, size, reason: name);
        expect(ours.height! * size, closeTo(style['line'] as num, 1e-9));
        expect(ours.fontWeight!.value, weight, reason: name);
        final em = style['letter_spacing_em'] as num?;
        expect(
          ours.letterSpacing,
          em == null ? null : closeTo(em * size, 1e-9),
        );
      }
    }
    expect(typeTable.keys.toSet(), names);
  });

  test('space', () {
    final space = _map(tokens['space']);
    expect(const [
      EdrakSpace.s2,
      EdrakSpace.s4,
      EdrakSpace.s6,
      EdrakSpace.s8,
      EdrakSpace.s10,
      EdrakSpace.s12,
      EdrakSpace.s14,
      EdrakSpace.s16,
      EdrakSpace.s20,
    ], space['steps']);
    expect(EdrakSpace.screenSide, space['screen_side']);
    expect(EdrakSpace.listSide, space['list_side']);
    const b = EdrakSpace.bubble;
    expect(b.left, b.right);
    expect(
      '${b.top.toInt()} top, ${b.left.toInt()} sides, ${b.bottom.toInt()} bottom',
      space['bubble'],
    );
  });

  test('radii', () {
    List<double> corners(BorderRadius r) => [
      r.topLeft.x,
      r.topRight.x,
      r.bottomRight.x,
      r.bottomLeft.x,
    ];
    expect({
      'pill': EdrakRadius.pill,
      'card': EdrakRadius.card,
      'sheet': EdrakRadius.sheet,
      'tile': EdrakRadius.tile,
      'row': EdrakRadius.row,
      'small': EdrakRadius.small,
      'snackbar': EdrakRadius.snackbar,
      'bubble_theirs': corners(EdrakRadius.bubbleTheirs),
      'bubble_mine': corners(EdrakRadius.bubbleMine),
      'order': 'top-left, top-right, bottom-right, bottom-left',
    }, tokens['radius']);
  });

  test('touch size', () {
    expect({'min_target': EdrakTouch.minTarget}, tokens['touch']);
  });

  group('motion', () {
    final motion = _map(tokens['motion']);
    final items = _map(motion['items']);

    test('times and curves', () {
      expect(motionTable.keys.toSet(), items.keys.toSet());
      for (final MapEntry(key: name, value: ours) in motionTable.entries) {
        final item = _map(items[name]);
        expect(ours.duration.inMilliseconds, item['ms'], reason: name);
        // The four numbers behind the CSS names.
        final curve = switch (item['curve']) {
          'ease-out' => [0, 0, .58, 1],
          'ease-in-out' => [.42, 0, .58, 1],
          'linear' => null,
          final Object numbers => numbers,
          null => fail('$name has no curve'),
        };
        if (curve == null) {
          expect(ours.curve, Curves.linear, reason: name);
        } else {
          final c = ours.curve as Cubic;
          expect([c.a, c.b, c.c, c.d], curve, reason: name);
        }
      }
    });

    test('the numbers inside the texts', () {
      String use(String name) => _map(items[name])['use'] as String;
      expect(use('press'), contains('to ${EdrakMotions.pressScale} '));
      for (final name in ['call_breathe_calm', 'call_breathe_warning']) {
        expect(use(name), contains('to ${EdrakMotions.breatheScale},'));
      }
      expect(
        use('warning_ring'),
        contains(' ${EdrakMotions.warningRingTimes} times'),
      );
      expect(
        use('hold_ring'),
        contains(' ${EdrakMotions.holdRingBack.inMilliseconds} ms '),
      );
      expect(
        motion['rule'],
        contains('fade of ${EdrakMotions.reduced.duration.inMilliseconds} ms'),
      );
    });
  });

  test('a shadow is as soft as in the design', () {
    // CSS: the blur is half of the number.
    for (final shadow in [EdrakShadows.glass, EdrakShadows.warningCard]) {
      expect(shadow.box.blurSigma, closeTo(shadow.blur / 2, 1e-9));
    }
    expect(EdrakShadows.helpHalo.box.blurSigma, 0);
  });
}

Map<String, Object?> _map(Object? value) => value! as Map<String, Object?>;

String _camel(String name) => name.replaceAllMapped(
  RegExp('[-_ ](.)'),
  (match) => match[1]!.toUpperCase(),
);

final _colourPattern = RegExp(
  r'#([0-9A-Fa-f]{6})|rgba\((\d+),(\d+),(\d+),([\d.]+)\)',
);

List<Color> _colours(String css) => [
  for (final m in _colourPattern.allMatches(css))
    if (m[1] != null)
      Color(0xFF000000 | int.parse(m[1]!, radix: 16))
    else
      Color.fromRGBO(
        int.parse(m[2]!),
        int.parse(m[3]!),
        int.parse(m[4]!),
        double.parse(m[5]!),
      ),
];

Color _colour(String css) {
  expect(_colourPattern.stringMatch(css), css, reason: 'one plain colour');
  return _colours(css).single;
}

/// The numbers outside the colours.
List<double> _numbers(String css) => [
  for (final m in RegExp(
    r'\d*\.?\d+',
  ).allMatches(css.replaceAll(_colourPattern, '')))
    double.parse(m[0]!),
];

void _expectShadow(EdrakShadow ours, String css) {
  final [dx, dy, blur, ...spread] = _numbers(css);
  expect(dx, 0);
  expect(
    [ours.dy, ours.blur, ours.spread, ours.color],
    [dy, blur, spread.firstOrNull ?? 0, _colours(css).single],
  );
}

void _expectGlow(RadialGradient ours, String css) {
  expect(css, startsWith('radial-gradient(closest-side,'));
  // In a square box, half of the side is the closest side.
  expect(ours.radius, .5);
  expect(ours.center, Alignment.center);
  expect(ours.colors, _colours(css));
  expect(ours.stops, [0, _numbers(css).single / 100, 1]);
}
