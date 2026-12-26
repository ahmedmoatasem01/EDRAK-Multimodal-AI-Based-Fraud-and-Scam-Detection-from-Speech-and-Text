import 'package:edrak/app.dart';
import 'package:edrak/data/fake/scripts.dart';
import 'package:edrak/design/logo.dart';
import 'package:edrak/features/gallery/script_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('the dev menu plays a script to its end, and then another one', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(390, 3000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const ProviderScope(child: EdrakApp()));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(EdrakLogoIntro));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    for (final script in Script.values) {
      expect(find.text(script.label), findsOneWidget);
    }

    Future<void> play(Script script) async {
      await tester.tap(find.text(script.label));
      await tester.pump();
      for (var i = 0; i < 1200; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        if (find.text('online, finished').evaluate().isNotEmpty) return;
      }
      fail('${script.label} did not finish');
    }

    await play(Script.bankScamChat);
    expect(find.text('warn, warn:request, with sound'), findsWidgets);
    expect(tester.takeException(), isNull);
    Navigator.of(tester.element(find.byType(ScriptScreen))).pop();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    await play(Script.empty);
    expect(find.textContaining('Them: '), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
}
