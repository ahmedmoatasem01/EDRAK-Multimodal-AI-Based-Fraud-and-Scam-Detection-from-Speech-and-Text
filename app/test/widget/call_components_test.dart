import 'package:edrak/design/icons.dart';
import 'package:edrak/design/widgets/avatar.dart';
import 'package:edrak/design/widgets/call_circles.dart';
import 'package:edrak/design/widgets/call_dock.dart';
import 'package:edrak/design/widgets/footer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'host.dart';

void main() {
  testWidgets('the footer changes the page and the round button', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    var tab = EdrakTab.chats;
    final done = <String>[];
    await tester.pumpWidget(
      host(
        StatefulBuilder(
          builder: (context, setState) => EdrakFooter(
            tab: tab,
            newAlert: true,
            onTab: (value) => setState(() => tab = value),
            onNewChat: () => done.add('chat'),
            onNewCall: () => done.add('call'),
          ),
        ),
      ),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('Chats')),
      isSemantics(isSelected: true, isButton: true),
    );
    await tester.tap(find.bySemanticsLabel('New chat'));
    await tester.tap(find.bySemanticsLabel('Calls'));
    await tester.pumpAndSettle();
    expect(tab, EdrakTab.calls);
    await tester.tap(find.bySemanticsLabel('New call'));
    await tester.tap(find.bySemanticsLabel('Shield, new alert'));
    await tester.pumpAndSettle();
    expect(tab, EdrakTab.shield);
    await tester.tap(find.bySemanticsLabel('New chat'));
    expect(done, ['chat', 'call', 'chat']);
    handle.dispose();
  });

  testWidgets('the footer fits a small phone with the largest text', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(360, 640)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final tab in EdrakTab.values) {
      await tester.pumpWidget(
        host(
          MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(3.1)),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: EdrakFooter(
                tab: tab,
                onTab: (_) {},
                onNewChat: () {},
                onNewCall: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: tab.name);
    }
  });

  testWidgets('the dock has three buttons and no keypad', (tester) async {
    final handle = tester.ensureSemantics();
    final done = <String>[];
    Widget dock({bool muted = false}) => host(
      EdrakCallDock(
        muted: muted,
        onSpeaker: () => done.add('speaker'),
        onMute: () => done.add('mute'),
        onEnd: () => done.add('end'),
      ),
    );
    await tester.pumpWidget(dock());
    for (final label in ['Speaker', 'Mute', 'End call']) {
      await tester.tap(find.bySemanticsLabel(label));
    }
    expect(done, ['speaker', 'mute', 'end']);
    bool keypad(Widget widget) =>
        widget is EdrakIcon && widget.icon == EdrakIcons.keypad;
    expect(find.byWidgetPredicate(keypad), findsNothing);
    expect(
      tester.getSemantics(find.bySemanticsLabel('Mute')),
      isSemantics(hasToggledState: true, isToggled: false),
    );
    await tester.pumpWidget(dock(muted: true));
    expect(
      tester.getSemantics(find.bySemanticsLabel('Mute')),
      isSemantics(hasToggledState: true, isToggled: true),
    );
    handle.dispose();
  });

  testWidgets('the circles go from calm to warned and back', (tester) async {
    Widget circles({required bool warned, bool less = false}) => host(
      EdrakCallCircles('Mariam Adel', saved: true, warned: warned),
      less: less,
    );
    double size() => tester.getSize(find.byType(EdrakAvatar)).width;
    for (final less in [false, true]) {
      await tester.pumpWidget(circles(warned: false, less: less));
      await tester.pump(const Duration(seconds: 1));
      expect(size(), 112);
      await tester.pumpWidget(circles(warned: true, less: less));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(size(), 104);
      expect(tester.hasRunningAnimations, !less);
      await tester.pumpWidget(circles(warned: false, less: less));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(size(), 112);
    }
  });
}
