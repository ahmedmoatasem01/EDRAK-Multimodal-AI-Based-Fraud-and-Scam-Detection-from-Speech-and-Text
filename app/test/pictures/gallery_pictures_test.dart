import 'dart:io';

import 'package:alchemist/alchemist.dart';
import 'package:edrak/features/gallery/gallery_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/widgets.dart';

/// A picture test for every state in the gallery.
void main() {
  for (final section in gallerySections) {
    for (final item in section.items) {
      goldenTest(
        '${section.name}: ${item.name}',
        fileName: item.name.replaceAll(RegExp('[^A-Za-z0-9]+'), '_'),
        // See flutter_test_config.dart.
        skip: !Platform.isLinux,
        constraints: BoxConstraints(maxWidth: item.width),
        pumpBeforeTest: (tester) async {
          // The wallpaper loads outside the test clock.
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
          await tester.pumpAndSettle();
        },
        builder: () => Builder(
          builder: (context) => MediaQuery(
            // Nothing repeats then, so the picture is always the same.
            data: MediaQuery.of(context).copyWith(reduceMotion: true),
            child: SizedBox(width: item.width, child: item.builder(context)),
          ),
        ),
      );
    }
  }

  test('no two states share a picture', () {
    final names = [
      for (final section in gallerySections)
        for (final item in section.items) item.name,
    ];
    expect(names.toSet(), hasLength(names.length));
  });
}
