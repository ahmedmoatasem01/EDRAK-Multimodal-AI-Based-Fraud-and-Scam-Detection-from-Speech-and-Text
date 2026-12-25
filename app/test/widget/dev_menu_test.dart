import 'package:edrak/app.dart';
import 'package:edrak/data/backend_provider.dart';
import 'package:edrak/data/fake/scripts.dart';
import 'package:edrak/data/repositories/backend.dart';
import 'package:edrak/design/logo.dart';
import 'package:edrak/features/chats/chats_page.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('the dev menu picks a script and opens the chats', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(390, 3000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const ProviderScope(child: EdrakApp()));
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(EdrakLogoIntro)),
    );
    await tester.tap(find.byType(EdrakLogoIntro));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    for (final script in Script.values) {
      expect(find.text(script.label), findsOneWidget);
    }
    // The same script again starts at its beginning.
    final before = <Backend>[container.read(backendProvider)];
    await tester.tap(find.text(Script.normalChat.label));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(container.read(scriptProvider), Script.normalChat);
    expect(container.read(backendProvider), isNot(before.single));
    expect(find.byType(ChatsPage), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
