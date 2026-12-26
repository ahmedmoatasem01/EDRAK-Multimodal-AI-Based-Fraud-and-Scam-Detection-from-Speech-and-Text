import 'package:edrak/app.dart';
import 'package:edrak/design/logo.dart';
import 'package:edrak/design/theme.dart';
import 'package:edrak/features/gallery/gallery_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final scale in [1.0, 2.0]) {
    testWidgets('every state fits, text at ${scale * 100} %', (tester) async {
      tester.view
        ..physicalSize = const Size(390, 1600)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      for (final section in gallerySections) {
        for (final item in section.items) {
          await tester.pumpWidget(
            MaterialApp(
              theme: edrakTheme(),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  reduceMotion: true,
                  textScaler: TextScaler.linear(scale),
                ),
                child: child!,
              ),
              home: Material(
                child: Align(
                  alignment: Alignment.topLeft,
                  child: SizedBox(
                    width: item.width,
                    child: Builder(builder: item.builder),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: item.name);
        }
      }
    });
  }

  testWidgets(
    'in the dev build the logo opens the menu, and the menu the gallery',
    (tester) async {
      await tester.pumpWidget(const ProviderScope(child: EdrakApp()));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(EdrakLogoIntro));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text('Gallery'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(GalleryScreen), findsOneWidget);
      expect(find.text(gallerySections.first.name), findsOneWidget);
      // Down to the end, so that every part is built with its movements.
      await tester.scrollUntilVisible(
        find.text(gallerySections.last.items.last.name),
        600,
        maxScrolls: 200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
