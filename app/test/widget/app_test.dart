import 'package:edrak/app.dart';
import 'package:edrak/data/backend_provider.dart';
import 'package:edrak/data/fake/scripts.dart';
import 'package:edrak/data/local/on_phone.dart';
import 'package:edrak/design/tokens.dart';
import 'package:edrak/features/chats/chats_page.dart';
import 'package:edrak/features/welcome/welcome_screen.dart';
import 'package:edrak/texts.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../still_store.dart';

/// A phone that has seen the page of the permissions.
Widget _app() => ProviderScope(
  overrides: [
    onPhoneProvider.overrideWithValue(MemoryPhone({'permissions_seen': '1'})),
  ],
  child: const EdrakApp(),
);

void main() {
  testWidgets('the app opens on the black Welcome page', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    expect(find.byType(WelcomeScreen), findsOneWidget);
    expect(
      tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
      EdrakColours.ground,
    );
  });

  testWidgets('Google signs in and opens the chats', (tester) async {
    tester.view
      ..physicalSize = const Size(390, 844)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    await tester.tap(find.text(Texts.continueWithGoogle));
    await tester.pump();
    // The sign-in, then who I am.
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(ChatsPage), findsOneWidget);
    expect(find.byType(WelcomeScreen), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  for (final script in Script.values) {
    testWidgets('sign-in works with the script "${script.label}"', (
      tester,
    ) async {
      tester.view
        ..physicalSize = const Size(390, 844)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_app());
      await tester.pumpAndSettle();
      ProviderScope.containerOf(tester.element(find.byType(WelcomeScreen)))
          .read(scriptProvider.notifier)
          .play(script);
      await tester.tap(find.text(Texts.continueWithGoogle));
      await tester.pump();
      // The sign-in, then who I am.
      await tester.pump(script.answer + const Duration(milliseconds: 50));
      await tester.pump(script.answer + const Duration(milliseconds: 50));
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(ChatsPage), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
