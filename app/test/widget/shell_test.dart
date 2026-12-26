import 'package:edrak/design/widgets/avatar.dart';
import 'package:edrak/design/widgets/footer.dart';
import 'package:edrak/features/calls/calls_page.dart';
import 'package:edrak/features/chats/chats_page.dart';
import 'package:edrak/features/contacts/people_page.dart';
import 'package:edrak/features/profile/profile_page.dart';
import 'package:edrak/features/shield/shield_page.dart';
import 'package:edrak/texts.dart';
import 'package:flutter_test/flutter_test.dart';

import 'open_app.dart';

void main() {
  for (final (size, text) in sizes) {
    testWidgets('every button of the frame works at $size, text $text', (
      tester,
    ) async {
      final app = await OpenApp.start(tester, size: size, text: text);
      expect(find.byType(ChatsPage), findsOneWidget);
      expect(find.byType(CallsPage), findsNothing);
      expect(find.text('NH'), findsOneWidget);

      await app.tap(find.bySemanticsLabel(Texts.newChat));
      expect(find.byType(PeoplePage), findsOneWidget);
      await app.tap(find.bySemanticsLabel(Texts.back));

      await app.tap(find.bySemanticsLabel(Texts.calls));
      expect(find.byType(CallsPage), findsOneWidget);
      expect(find.byType(ChatsPage), findsNothing);
      await app.tap(find.bySemanticsLabel(Texts.newCall));
      expect(find.byType(PeoplePage), findsOneWidget);
      await app.tap(find.bySemanticsLabel(Texts.back));
      expect(find.byType(CallsPage), findsOneWidget);

      await app.tap(find.bySemanticsLabel(Texts.shield));
      expect(find.byType(ShieldPage), findsOneWidget);
      await app.tap(find.byType(EdrakAvatar));
      expect(find.byType(ProfilePage), findsOneWidget);
      await app.tap(find.bySemanticsLabel(Texts.back));

      await app.tap(find.bySemanticsLabel(Texts.chats));
      expect(find.byType(ChatsPage), findsOneWidget);
      await app.close();
    });
  }

  testWidgets('Back goes to Chats first', (tester) async {
    final app = await OpenApp.start(tester);
    await app.tap(find.bySemanticsLabel(Texts.calls));
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(ChatsPage), findsOneWidget);
    expect(find.byType(EdrakFooter), findsOneWidget);
    await app.close();
  });
}
