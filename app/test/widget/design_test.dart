import 'dart:io';

import 'package:edrak/design/motion.dart';
import 'package:edrak/design/typography.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the bundled font and its licence are the ones of the design', () {
    for (final name in ['ReadexPro-Variable.ttf', 'OFL.txt']) {
      expect(
        File('assets/fonts/$name').readAsBytesSync(),
        File('../design/ui_handoff/fonts/$name').readAsBytesSync(),
        reason: name,
      );
    }
  });

  testWidgets('the app bundles the font, and its weights look different', (
    tester,
  ) async {
    final manifest = await rootBundle.loadString('FontManifest.json');
    expect(manifest, contains('assets/fonts/ReadexPro-Variable.ttf'));
    final loader = FontLoader(EdrakType.family)
      ..addFont(rootBundle.load('assets/fonts/ReadexPro-Variable.ttf'));
    await tester.runAsync(loader.load);

    double width(TextStyle style, String text) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: TextDirection.ltr,
      )..layout();
      final width = painter.width;
      painter.dispose();
      return width;
    }

    for (final text in ['Shared the code', 'إدراك']) {
      final widths = [
        width(EdrakType.body400, text),
        width(EdrakType.body500, text),
        width(EdrakType.body600, text),
      ];
      expect(widths[0], lessThan(widths[1]), reason: text);
      expect(widths[1], lessThan(widths[2]), reason: text);
    }
  });

  testWidgets('the licence of the font is in the licence list', (tester) async {
    registerFontLicence();
    final entries = await tester.runAsync(LicenseRegistry.licenses.toList);
    final ours = entries!.where((e) => e.packages.contains(EdrakType.family));
    expect(
      ours.single.paragraphs.map((p) => p.text).join(' '),
      contains('SIL OPEN FONT LICENSE'),
    );
  });

  testWidgets('less motion: Android and iPhone settings both count', (
    tester,
  ) async {
    Future<EdrakMotion> motion(MediaQueryData data) async {
      late EdrakMotion result;
      await tester.pumpWidget(
        MediaQuery(
          data: data,
          child: Builder(
            builder: (context) {
              result = EdrakMotions.cardIn.of(context);
              return const SizedBox();
            },
          ),
        ),
      );
      return result;
    }

    expect(await motion(const MediaQueryData()), EdrakMotions.cardIn);
    expect(
      await motion(const MediaQueryData(disableAnimations: true)),
      EdrakMotions.reduced,
    );
    expect(
      await motion(const MediaQueryData(reduceMotion: true)),
      EdrakMotions.reduced,
    );
  });
}
