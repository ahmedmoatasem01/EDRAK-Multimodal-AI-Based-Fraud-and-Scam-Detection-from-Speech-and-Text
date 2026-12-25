import 'package:edrak/app.dart';
import 'package:edrak/data/backend_provider.dart';
import 'package:edrak/design/widgets/avatar.dart';
import 'package:edrak/design/widgets/footer.dart';
import 'package:edrak/features/calls/calls_page.dart';
import 'package:edrak/features/chats/chats_page.dart';
import 'package:edrak/features/gallery/later_screen.dart';
import 'package:edrak/features/shield/shield_page.dart';
import 'package:edrak/features/welcome/welcome_screen.dart';
import 'package:edrak/router.dart';
import 'package:edrak/texts.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Future<void> open(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    double text = 1,
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [clockProvider.overrideWithValue(tester.binding.clock.now)],
        child: const EdrakApp(),
      ),
    );
    await tester.pumpAndSettle();
    GoRouter.of(tester.element(find.byType(WelcomeScreen))).go(Routes.chats);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> tap(WidgetTester tester, Finder what) async {
    await tester.tap(what);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  for (final (size, text) in const [
    (Size(390, 844), 1.0),
    (Size(360, 640), 1.0),
    (Size(360, 640), 2.0),
  ]) {
    testWidgets('every button of the frame works at $size, text $text', (
      tester,
    ) async {
      await open(tester, size: size, text: text);
      expect(find.byType(ChatsPage), findsOneWidget);
      expect(find.byType(CallsPage), findsNothing);
      expect(find.text('NH'), findsOneWidget);

      await tap(tester, find.bySemanticsLabel(Texts.newChat));
      expect(find.byType(LaterScreen), findsOneWidget);
      await tap(tester, find.text('Back'));

      await tap(tester, find.bySemanticsLabel(Texts.calls));
      expect(find.byType(CallsPage), findsOneWidget);
      expect(find.byType(ChatsPage), findsNothing);
      await tap(tester, find.bySemanticsLabel(Texts.newCall));
      expect(find.byType(LaterScreen), findsOneWidget);
      await tap(tester, find.text('Back'));
      expect(find.byType(CallsPage), findsOneWidget);

      await tap(tester, find.bySemanticsLabel(Texts.shield));
      expect(find.byType(ShieldPage), findsOneWidget);
      await tap(tester, find.byType(EdrakAvatar));
      expect(find.byType(LaterScreen), findsOneWidget);
      await tap(tester, find.text('Back'));

      await tap(tester, find.bySemanticsLabel(Texts.chats));
      expect(find.byType(ChatsPage), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('Back goes to Chats first', (tester) async {
    await open(tester);
    await tap(tester, find.bySemanticsLabel(Texts.calls));
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(ChatsPage), findsOneWidget);
    expect(find.byType(EdrakFooter), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
