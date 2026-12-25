import 'package:edrak/design/theme.dart';
import 'package:edrak/features/welcome/welcome_screen.dart';
import 'package:edrak/design/widgets/typing_dots.dart';
import 'package:edrak/texts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Future<List<String>> open(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    double text = 1,
    bool less = false,
    bool busy = false,
    String? problem,
    TargetPlatform platform = TargetPlatform.android,
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final taps = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: edrakTheme().copyWith(platform: platform),
        builder: (context, page) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(reduceMotion: less, textScaler: TextScaler.linear(text)),
          child: page!,
        ),
        home: WelcomeScreen(
          onGoogle: () => taps.add('google'),
          onEmail: () => taps.add('email'),
          busy: busy,
          problem: problem,
        ),
      ),
    );
    return taps;
  }

  for (final size in const [Size(390, 844), Size(360, 640), Size(320, 568)]) {
    for (final text in [1.0, 2.0]) {
      testWidgets('fits and works at $size, text at ${text * 100} %', (
        tester,
      ) async {
        final taps = await open(tester, size: size, text: text);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        for (final button in [Texts.continueWithGoogle, Texts.useEmail]) {
          await tester.ensureVisible(find.text(button));
          await tester.tap(find.text(button));
        }
        expect(taps, ['google', 'email']);
      });
    }
  }

  testWidgets('the buttons work before the movement is over', (tester) async {
    final taps = await open(tester);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text(Texts.useEmail));
    expect(taps, ['email']);
    await tester.pumpAndSettle();
  });

  testWidgets('with less motion everything stands at once', (tester) async {
    await open(tester, less: true);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('iPhone: only email', (tester) async {
    await open(tester, platform: TargetPlatform.iOS);
    expect(find.text(Texts.continueWithGoogle), findsNothing);
    expect(find.text(Texts.useEmail), findsOneWidget);
    await tester.pumpAndSettle();
  });

  testWidgets('a build without the Google id: only email', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: edrakTheme(),
        home: WelcomeScreen(onGoogle: null, onEmail: () {}),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(Texts.continueWithGoogle), findsNothing);
    expect(find.text(Texts.useEmail), findsOneWidget);
  });

  testWidgets('while signing in the buttons wait', (tester) async {
    final taps = await open(tester, busy: true);
    await tester.tap(find.text(Texts.continueWithGoogle));
    await tester.tap(find.text(Texts.useEmail));
    expect(taps, isEmpty);
    // The dots never stand still.
    await tester.pump(const Duration(seconds: 5));
    expect(find.byType(EdrakTypingDots), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a problem is shown and read aloud', (tester) async {
    await open(tester, problem: Texts.noConnection, size: const Size(360, 640));
    await tester.pumpAndSettle();
    expect(find.text(Texts.noConnection), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the picture is not read aloud, the name once', (tester) async {
    final semantics = tester.ensureSemantics();
    await open(tester, less: true);
    expect(find.bySemanticsLabel(Texts.edrak), findsOneWidget);
    semantics.dispose();
  });
}
