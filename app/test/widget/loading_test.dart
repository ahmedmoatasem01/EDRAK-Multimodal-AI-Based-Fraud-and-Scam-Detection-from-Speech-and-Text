import 'package:edrak/data/fake/scripts.dart';
import 'package:edrak/data/local/store.dart';
import 'package:edrak/data/local/store_data.dart';
import 'package:edrak/design/widgets/pill_button.dart';
import 'package:edrak/design/widgets/typing_dots.dart';
import 'package:edrak/design/widgets/waiting.dart';
import 'package:edrak/features/contacts/person_page.dart';
import 'package:edrak/features/profile/blocked_page.dart';
import 'package:edrak/features/report/missed_scam_page.dart';
import 'package:edrak/features/shell/loading.dart';
import 'package:edrak/router.dart';
import 'package:edrak/texts.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../still_store.dart';
import 'open_app.dart';

void main() {
  Future<StillStore> show(
    WidgetTester tester,
    Widget page,
    StoreData data,
  ) async {
    final store = StillStore(data);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [storeProvider.overrideWith(() => store)],
        child: MaterialApp(home: page),
      ),
    );
    return store;
  }

  final rows = find.byType(EdrakLoadingRows);

  testWidgets('nothing flickers, and later it says why it takes long', (
    tester,
  ) async {
    await show(tester, const LoadingList(), const StoreData(online: true));
    expect(rows, findsNothing);
    await tester.pump(const Duration(milliseconds: 299));
    expect(rows, findsNothing);
    await tester.pump(const Duration(milliseconds: 1));
    expect(rows, findsOneWidget);
    expect(find.bySemanticsLabel(Texts.loading), findsOneWidget);
    await tester.pump(const Duration(seconds: 7));
    expect(find.text(Texts.slow), findsNothing);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text(Texts.slow), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('without a connection it says so after a moment', (tester) async {
    await show(tester, const LoadingList(), const StoreData());
    await tester.pump(const Duration(milliseconds: 2900));
    expect(find.text(Texts.offline), findsNothing);
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text(Texts.offline), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  for (final (page, empty) in [
    (const BlockedPage(), Texts.nobodyBlocked),
    (const MissedScamChatsPage(), Texts.nothingToReport),
    (const PersonPage('omar'), Texts.wentWrong),
  ]) {
    testWidgets('$page says "$empty" only when it knows', (tester) async {
      await show(tester, page, const StoreData(online: true));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text(empty), findsNothing);
      expect(rows, findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await show(tester, page, const StoreData(online: true, loaded: true));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text(empty), findsOneWidget);
      expect(rows, findsNothing);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('a button that waits keeps its size and cannot be pressed', (
    tester,
  ) async {
    var pressed = 0;
    Widget button({required bool waiting}) => MaterialApp(
      home: Center(
        child: EdrakPillButton(
          'Send code',
          wide: false,
          waiting: waiting,
          onTap: () => pressed++,
        ),
      ),
    );
    await tester.pumpWidget(button(waiting: false));
    final size = tester.getSize(find.byType(EdrakPillButton));
    await tester.tap(find.byType(EdrakPillButton));
    expect(pressed, 1);
    await tester.pumpWidget(button(waiting: true));
    expect(find.byType(EdrakTypingDots), findsNothing);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(EdrakTypingDots), findsOneWidget);
    expect(tester.getSize(find.byType(EdrakPillButton)), size);
    // Read together with the name of the button.
    expect(
      tester.getSemantics(find.byType(EdrakPillButton)).label,
      '${Texts.loading}\nSend code',
    );
    await tester.tap(find.byType(EdrakPillButton));
    expect(pressed, 1);
    await tester.pumpWidget(button(waiting: false));
    expect(find.byType(EdrakTypingDots), findsNothing);
  });

  testWidgets('the script "Slow" shows rows, then the chats', (tester) async {
    final app = await OpenApp.start(
      tester,
      script: Script.slow,
      at: Routes.chats,
    );
    expect(rows, findsOneWidget);
    await app.until(() => app.data.loaded);
    await app.wait();
    expect(rows, findsNothing);
    await app.close();
  });
}
