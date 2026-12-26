import 'package:edrak/data/fake/scripts.dart';
import 'package:edrak/design/widgets/bubble.dart';
import 'package:edrak/features/chat/link_sheet.dart';
import 'package:edrak/texts.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'chat_test.dart' show openChat;
import 'open_app.dart';

/// Taps the first link on the page as a finger does.
Future<void> tapLink(OpenApp app) async {
  final text = find.descendant(
    of: find.byType(EdrakBubble),
    matching: find.byWidgetPredicate(
      (widget) => widget is RichText && _linkAt(widget) != null,
    ),
  );
  await app.tester.ensureVisible(text.first);
  await app.wait();
  final paragraph = app.tester.renderObject<RenderParagraph>(text.first);
  final at = _linkAt(app.tester.widget<RichText>(text.first))!;
  final box = paragraph
      .getBoxesForSelection(TextSelection(baseOffset: at, extentOffset: at + 3))
      .first
      .toRect();
  await app.tester.tapAt(paragraph.localToGlobal(box.center));
  await app.wait();
}

int? _linkAt(RichText widget) {
  int? found;
  var at = 0;
  widget.text.visitChildren((span) {
    if (span is TextSpan) {
      if (span.recognizer is TapGestureRecognizer) {
        found = at;
        return false;
      }
      at += span.text?.length ?? 0;
    }
    return true;
  });
  return found;
}

void main() {
  for (final (size, text) in sizes) {
    testWidgets('a link with no risk, its buttons, at $size, text $text', (
      tester,
    ) async {
      final opened = <Uri>[];
      var works = false;
      final app = await openChat(
        tester,
        Script.offline,
        size: size,
        text: text,
        openLink: (address) async {
          opened.add(address);
          return works;
        },
      );
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String;
          }
          return null;
        },
      );
      await app.until(
        () => app.data.chats.values.any(
          (chat) => chat.facts.values.any((d) => d.links?.isNotEmpty ?? false),
        ),
      );
      await tapLink(app);
      expect(find.text('menu.example'), findsOneWidget);
      expect(find.text(Texts.linkNoRisk), findsOneWidget);
      expect(opened, isEmpty);
      await app.tap(find.text(Texts.copy));
      expect(copied, 'https://menu.example/elsayed-grill');
      expect(find.byType(LinkSheet), findsNothing);

      await tapLink(app);
      await app.tap(find.text(Texts.open));
      expect(find.text(Texts.wentWrong), findsOneWidget);
      works = true;
      await app.tap(find.text(Texts.open));
      expect(find.byType(LinkSheet), findsNothing);
      expect(opened, hasLength(2));
      expect('${opened.last}', 'https://menu.example/elsayed-grill');
      await app.toTheEnd();
      await app.close();
    });
  }

  testWidgets('a link with a high risk cannot be opened', (tester) async {
    final app = await openChat(tester, Script.lookAlikeLink);
    await app.toTheEnd();
    await tapLink(app);
    expect(find.text('quickpost-release.example'), findsOneWidget);
    expect(find.text(Texts.linkCopies('quickpost.example')), findsOneWidget);
    expect(find.text(Texts.copy), findsOneWidget);
    expect(find.text(Texts.open), findsNothing);
    await app.close();
  });

  testWidgets('"Open" goes away when a worse answer comes', (tester) async {
    final app = await openChat(tester, Script.slow);
    await tapLink(app);
    expect(find.text(Texts.linkNotChecked), findsOneWidget);
    expect(find.text(Texts.open), findsOneWidget);
    await app.toTheEnd();
    await app.wait(const Duration(seconds: 8));
    expect(find.byType(LinkSheet), findsOneWidget);
    expect(find.text(Texts.linkNotChecked), findsNothing);
    expect(find.text(Texts.open), findsNothing);
    await app.close();
  });
}
