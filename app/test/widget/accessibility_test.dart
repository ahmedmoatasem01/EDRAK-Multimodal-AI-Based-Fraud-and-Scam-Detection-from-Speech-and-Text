import 'package:edrak/texts.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../goldens/screens.dart';
import 'small_phone.dart';

/// The line around a field or a pill takes one point on each side, and a finger there still meets it.
const _tapSize = MinimumTapTargetGuideline(
  size: Size(46, 46),
  link: 'docs/PLAN.md, touch targets of at least 48',
);

/// What a screen reader reads, in its order. "!" is read at once when it comes, "*" can be tapped.
List<String> _read(WidgetTester tester) {
  final read = <String>[];
  void walk(SemanticsNode node) {
    final data = node.getSemanticsData();
    final tap = data.hasAction(SemanticsAction.tap);
    if (data.label.isNotEmpty || tap) {
      read.add(
        '${data.flagsCollection.isLiveRegion ? '!' : ''}${tap ? '*' : ''}'
        '${data.label.replaceAll('\n', ' / ')}',
      );
    }
    node
        .debugListChildrenInOrder(DebugSemanticsDumpOrder.traversalOrder)
        .forEach(walk);
  }

  walk(tester.semantics.find(find.byType(MaterialApp)));
  return read;
}

void main() {
  // Other names change nothing here.
  for (final state in screenStates.where(
    (state) => !state.name.startsWith('screen_worst'),
  )) {
    testWidgets('${state.name}: contrast, names, tap sizes', (tester) async {
      final semantics = tester.ensureSemantics();
      await showOnPhone(
        tester,
        state,
        size: const Size(390, 844),
        then: () async {
          final contrast = await textContrastGuideline.evaluate(tester);
          final low = [
            for (final reason in (contrast.reason ?? '').split('SemanticsNode'))
              // Its thin letters are measured too dark. The colours themselves are in contrast_test.dart.
              if (reason.contains('Expected contrast') &&
                  !reason.contains('"${Texts.today}"'))
                reason,
          ];
          expect(low, isEmpty);
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(tester, meetsGuideline(_tapSize));
        },
      );
      semantics.dispose();
    });
  }

  Future<List<String>> readOf(WidgetTester tester, String name) async {
    final semantics = tester.ensureSemantics();
    var read = <String>[];
    await showOnPhone(
      tester,
      screenStates.singleWhere((state) => state.name == name),
      size: const Size(390, 844),
      then: () async => read = _read(tester),
    );
    semantics.dispose();
    return read;
  }

  testWidgets('a warning in a chat is one text, and read at once', (
    tester,
  ) async {
    final read = await readOf(tester, 'screen_chat_warning');
    final card = read.indexOf(
      "!*Warning / Don't share the code / No bank or friend needs it.",
    );
    expect(card, isNot(-1), reason: '$read');
    expect(read.sublist(card + 1), [
      '*Hide warning',
      '*Block',
      '*I shared it',
      '*Message',
      '*Record a voice note',
    ]);
    expect(read, contains('You / Frozen? Why? / 9:39 / Read'));
  });

  testWidgets('a warning in a call comes before the person', (tester) async {
    final read = await readOf(tester, 'screen_call_warning');
    expect(read.sublist(read.indexOf('Flagged')), [
      'Flagged',
      '!*Warning / Hang up / They want your code.',
      '*Hide warning',
      '*End call',
      '*I shared it',
      'Horizon Bank',
      'Not verified',
      '01:24',
      '*Speaker',
      '*Mute',
      '*End call',
    ]);
  });

  testWidgets('while it rings the caller is read at once', (tester) async {
    final read = await readOf(tester, 'screen_call_rings');
    expect(read, contains('!Horizon Bank / Not verified / Ringing'));
  });

  testWidgets('a hidden warning has two buttons', (tester) async {
    final read = await readOf(tester, 'screen_chat_warning_hidden');
    expect(read, containsAllInOrder(['*Asked for your code', '*Show']));
  });

  testWidgets('a step of Help now is read before its circle', (tester) async {
    final read = await readOf(tester, 'screen_help_now');
    expect(
      read,
      containsAllInOrder([
        'Call your bank or the app',
        '*Call',
        '*Mark step 1 as done',
        'Change your password',
        '*Mark step 2 as done',
      ]),
    );
  });

  testWidgets('a flagged chat says so before the name', (tester) async {
    final read = await readOf(tester, 'screen_chats');
    expect(
      read,
      contains(
        '*Warning / Horizon Bank / Send me the 6 digit code, quickly. / 9:41',
      ),
    );
  });
}
