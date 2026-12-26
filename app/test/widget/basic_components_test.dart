import 'package:edrak/design/theme.dart';
import 'package:edrak/design/tokens.dart';
import 'package:edrak/design/typography.dart';
import 'package:edrak/design/widgets/avatar.dart';
import 'package:edrak/design/widgets/filter_chip.dart';
import 'package:edrak/design/widgets/listening_bars.dart';
import 'package:edrak/design/widgets/pill_button.dart';
import 'package:edrak/design/widgets/press.dart';
import 'package:edrak/design/widgets/sheet.dart';
import 'package:edrak/design/widgets/snackbar.dart';
import 'package:edrak/design/widgets/status_chip.dart';
import 'package:edrak/design/widgets/step_row.dart';
import 'package:edrak/features/gallery/gallery_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget host(Widget child, {bool less = false}) => MaterialApp(
  theme: edrakTheme(),
  builder: (context, page) => MediaQuery(
    data: MediaQuery.of(context).copyWith(reduceMotion: less),
    child: page!,
  ),
  home: Material(child: Center(child: child)),
);

void main() {
  test('initials', () {
    expect(initialsOf('Horizon Bank'), 'HB');
    expect(initialsOf('  mama '), 'M');
    expect(initialsOf('Ahmed Ali Hassan'), 'AA');
    expect(initialsOf(''), '');
    expect(initialsOf('محمد علي'), 'م\u200Cع');
  });

  testWidgets('everything that can be tapped takes at least 48 x 48', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(390, 1600)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var seen = 0;
    for (final section in gallerySections) {
      for (final item in section.items) {
        await tester.pumpWidget(
          host(
            SizedBox(
              width: item.width,
              child: Builder(builder: item.builder),
            ),
            less: true,
          ),
        );
        for (final element in find.byType(EdrakPress).evaluate()) {
          final size = element.size!;
          expect(size.width, greaterThanOrEqualTo(48), reason: item.name);
          expect(size.height, greaterThanOrEqualTo(48), reason: item.name);
          seen++;
        }
      }
    }
    expect(seen, greaterThan(10));
  });

  testWidgets('a button works by tap, keyboard and screen reader', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    var taps = 0;
    await tester.pumpWidget(
      host(EdrakPillButton('Block', onTap: () => taps++)),
    );
    await tester.tap(find.text('Block'));
    expect(taps, 1);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(taps, 2);
    expect(
      tester.getSemantics(find.byType(EdrakPillButton)),
      isSemantics(
        label: 'Block',
        isButton: true,
        isEnabled: true,
        hasTapAction: true,
      ),
    );

    await tester.pumpWidget(host(const EdrakPillButton('Block', onTap: null)));
    await tester.tap(find.text('Block'));
    expect(taps, 2);
    expect(
      tester.getSemantics(find.byType(EdrakPillButton)),
      isSemantics(isButton: true, isEnabled: false, hasTapAction: false),
    );
    handle.dispose();
  });

  testWidgets('a button gets smaller while pressed, but not with less motion', (
    tester,
  ) async {
    for (final less in [false, true]) {
      await tester.pumpWidget(
        host(EdrakPillButton('Block', onTap: () {}), less: less),
      );
      final finger = await tester.startGesture(
        tester.getCenter(find.text('Block')),
      );
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump(const Duration(milliseconds: 200));
      final scale = tester.widget<AnimatedScale>(find.byType(AnimatedScale));
      expect(scale.scale, less ? 1 : .95);
      await finger.up();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('nothing repeats with less motion', (tester) async {
    await tester.pumpWidget(
      host(const EdrakStatusChip(EdrakCallStatus.protected)),
    );
    await tester.pump();
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pumpWidget(
      host(const EdrakStatusChip(EdrakCallStatus.protected), less: true),
    );
    await tester.pumpAndSettle();
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('"Not checked" shows no sign of listening', (tester) async {
    await tester.pumpWidget(
      host(const EdrakStatusChip(EdrakCallStatus.notChecked)),
    );
    expect(find.byType(EdrakListeningBars), findsNothing);
    expect(find.text('Not checked'), findsOneWidget);
    expect(find.text('Protected'), findsNothing);
  });

  testWidgets('a filter says if it is chosen', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      host(EdrakFilterChip('All', selected: true, onTap: () {})),
    );
    expect(
      tester.getSemantics(find.byType(EdrakFilterChip)),
      isSemantics(label: 'All', isSelected: true, isButton: true),
    );
    handle.dispose();
  });

  testWidgets('a step can be marked and called', (tester) async {
    var marks = 0;
    var calls = 0;
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      host(
        EdrakStepRow(
          'Call your bank',
          number: 1,
          state: EdrakStepState.current,
          onMark: () => marks++,
          onCall: () => calls++,
        ),
      ),
    );
    await tester.tap(find.bySemanticsLabel('Mark step 1 as done'));
    await tester.tap(find.text('Call'));
    expect((marks, calls), (1, 1));
    handle.dispose();
  });

  testWidgets('Undo on the snackbar', (tester) async {
    var undone = false;
    await tester.pumpWidget(
      host(
        EdrakSnackbar(
          'Horizon Bank blocked',
          action: 'Undo',
          onAction: () => undone = true,
        ),
      ),
    );
    await tester.tap(find.text('Undo'));
    expect(undone, isTrue);
  });

  testWidgets('a sheet opens and closes', (tester) async {
    await tester.pumpWidget(
      host(
        Builder(
          builder: (context) => EdrakPillButton(
            'Open',
            onTap: () => showEdrakSheet<void>(
              context,
              builder: (_) => const EdrakSheet(title: 'Title', children: []),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('Title'), findsOneWidget);
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    expect(find.text('Title'), findsNothing);
  });

  testWidgets('Material adds nothing to the letters', (tester) async {
    await tester.pumpWidget(
      host(const Text('EDRAK', style: EdrakType.body400)),
    );
    final text = tester.widget<RichText>(find.byType(RichText));
    expect(text.text.style!.letterSpacing, 0);
    expect(text.text.style!.fontFamily, EdrakType.family);
    expect(EdrakColours.ink, text.text.style!.color);
  });
}
