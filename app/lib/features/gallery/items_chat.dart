import 'package:flutter/widgets.dart';

import '../../design/widgets/bubble.dart';
import '../../design/widgets/chat_box.dart';
import '../../design/widgets/hold_button.dart';
import '../../design/widgets/pills.dart';
import '../../design/widgets/voice_bubble.dart';
import '../../design/widgets/warning_card.dart';
import 'gallery_item.dart';

void _nothing() {}

const _chat = '03_chat_warning';
const _hold = '03b_chat_hold_to_send';

/// The loudness of the voice note in the approved picture.
final List<double> _bars = [
  for (final height in const [
    8, 14, 20, 12, 22, 16, 10, 18, 24, 14, 9, //
    16, 20, 12, 8, 15, 19, 11, 7, 13, 17, 10,
  ])
    height / 26,
];

/// Task 1.4: the parts of a chat.
final chatSections = [
  GallerySection('Bubbles', [
    GalleryItem(
      'bubble',
      (_) => const EdrakBubble(
        'Hello, this is the fraud team at Horizon Bank. Your card will be '
        'frozen today.',
        time: '9:38',
      ),
      width: 366,
      approved: const Approved(_chat, 12, 260, 366, 97),
    ),
    GalleryItem(
      'bubble marked',
      (_) => const EdrakBubble(
        'Send me the 6 digit code we just sent you, quickly.',
        time: '9:41',
        marks: [TextRange(start: 12, end: 24)],
      ),
      width: 366,
      approved: const Approved(_chat, 12, 532, 366, 75),
    ),
    _own('bubble mine, read', EdrakMessageState.read, approved: true),
    _own('bubble mine, sent', EdrakMessageState.sent),
    _own('bubble mine, sending', EdrakMessageState.sending),
    _own('bubble mine, not sent', EdrakMessageState.failed),
    GalleryItem(
      'bubble not checked',
      (_) => const EdrakBubble('See you at 5', time: '9:40', notChecked: true),
      width: 366,
    ),
    GalleryItem(
      'bubble arabic, marked',
      (_) => const EdrakBubble(
        'ابعتلي الكود اللي وصلك دلوقتي',
        time: '9:41',
        marks: [TextRange(start: 7, end: 12)],
      ),
      width: 366,
    ),
    GalleryItem(
      'bubble arabic, mine',
      (_) => const EdrakBubble(
        'ليه؟',
        time: '9:42',
        mine: true,
        state: EdrakMessageState.read,
      ),
      width: 366,
    ),
  ]),
  GallerySection('Voice notes', [
    GalleryItem(
      'voice marked',
      (_) => EdrakVoiceBubble(
        bars: _bars,
        duration: '0:14',
        marked: const (7, 13),
        onPlay: _nothing,
      ),
      width: 366,
      approved: const Approved(_chat, 12, 468, 366, 56),
    ),
    GalleryItem(
      'voice',
      (_) => EdrakVoiceBubble(bars: _bars, duration: '0:14', onPlay: _nothing),
      width: 366,
    ),
    GalleryItem(
      'voice playing',
      (_) => EdrakVoiceBubble(
        bars: _bars,
        duration: '0:08',
        playing: true,
        played: .45,
        onPlay: _nothing,
      ),
      width: 366,
    ),
    GalleryItem(
      'voice mine, read',
      (_) => EdrakVoiceBubble(
        bars: _bars,
        duration: '0:14',
        mine: true,
        state: EdrakMessageState.read,
        onPlay: _nothing,
      ),
      width: 366,
    ),
    GalleryItem(
      'voice mine, playing',
      (_) => EdrakVoiceBubble(
        bars: _bars,
        duration: '0:08',
        mine: true,
        playing: true,
        played: .45,
        state: EdrakMessageState.sent,
        onPlay: _nothing,
      ),
      width: 366,
    ),
    GalleryItem(
      'voice not checked',
      (_) => EdrakVoiceBubble(
        bars: _bars,
        duration: '0:14',
        notChecked: true,
        onPlay: _nothing,
      ),
      width: 366,
    ),
    GalleryItem(
      'voice mine, not sent',
      (_) => EdrakVoiceBubble(
        bars: _bars,
        duration: '0:14',
        mine: true,
        state: EdrakMessageState.failed,
        onPlay: _nothing,
        onRetry: _nothing,
      ),
      width: 366,
    ),
  ]),
  GallerySection('Chat pills', [
    GalleryItem(
      'day',
      (_) => const Center(heightFactor: 1, child: EdrakDayChip('Today')),
      width: 366,
      approved: const Approved(_chat, 12, 220, 366, 26),
    ),
    GalleryItem(
      'caution',
      (_) => const Center(
        heightFactor: 1,
        child: EdrakCautionPill("Says it's a bank. Not verified."),
      ),
      width: 366,
      approved: const Approved(_chat, 12, 365, 366, 34),
    ),
    GalleryItem(
      'caution, two lines',
      (_) => const Center(
        heightFactor: 1,
        child: EdrakCautionPill(
          'New number. Asks to continue in another app. Check it first.',
        ),
      ),
      width: 366,
    ),
    GalleryItem(
      'warning pill',
      (_) => const EdrakWarningPill('Asked for your code', onShow: _nothing),
      width: 366,
      approved: const Approved(_hold, 12, 674, 366, 48),
    ),
    GalleryItem(
      'code hint',
      (_) => const Align(
        alignment: Alignment.centerRight,
        heightFactor: 1,
        child: EdrakCodeHint(),
      ),
      width: 366,
      approved: const Approved(_hold, 12, 732, 366, 32),
    ),
  ]),
  GallerySection('Warning card', [
    GalleryItem(
      'card in a chat',
      (_) => const EdrakWarningCard(
        title: "Don't share the code",
        line: 'No bank ever asks for it.',
        first: 'Block',
        second: 'I shared it',
        onFirst: _nothing,
        onSecond: _nothing,
        onHide: _nothing,
      ),
      width: 366,
      approved: const Approved(_chat, 12, 617, 366, 143),
    ),
    GalleryItem(
      'card in a call',
      (_) => const EdrakWarningCard(
        title: 'Hang up',
        line: 'They want your code.',
        first: 'End call',
        second: 'I shared it',
        onFirst: _nothing,
        onSecond: _nothing,
        onHide: _nothing,
        inCall: true,
      ),
      width: 358,
      approved: const Approved('05_call_warning', 16, 108, 358, 143),
    ),
  ]),
  GallerySection('Chat box', [
    GalleryItem(
      'box empty',
      (_) => const _Box(),
      width: 326,
      approved: const Approved(_chat, 60, 766, 326, 64),
    ),
    GalleryItem(
      'box with text',
      (_) => const _Box(text: 'See you'),
      width: 326,
    ),
    GalleryItem(
      'box with a code',
      (_) => const _Box(text: '482913', code: true),
      width: 326,
      approved: const Approved(_hold, 60, 724, 326, 106),
    ),
    GalleryItem(
      'box during a call',
      (_) => const _Box(canRecord: false),
      width: 326,
    ),
  ]),
  GallerySection('Hold button', [
    for (final (name, held) in [
      ('hold, start', 0.0),
      ('hold, part', .4),
      ('hold, almost', .9),
    ])
      GalleryItem(
        name,
        (_) => SizedBox.square(
          dimension: 64,
          child: Center(
            child: EdrakHoldButton(onHeld: _nothing, held: held),
          ),
        ),
        width: 64,
        approved: held == 0 ? const Approved(_hold, 322, 766, 64, 64) : null,
      ),
  ]),
];

GalleryItem _own(
  String name,
  EdrakMessageState state, {
  bool approved = false,
}) => GalleryItem(
  name,
  (_) => EdrakBubble(
    'Frozen? Why?',
    time: '9:39',
    mine: true,
    state: state,
    onRetry: _nothing,
  ),
  width: 366,
  approved: approved ? const Approved(_chat, 12, 407, 366, 53) : null,
);

class _Box extends StatefulWidget {
  const _Box({this.text = '', this.code = false, this.canRecord = true});

  final String text;
  final bool code;
  final bool canRecord;

  @override
  State<_Box> createState() => _BoxState();
}

class _BoxState extends State<_Box> {
  late final _text = EdrakMessageController(text: widget.text)
    ..marks = [if (widget.code) TextRange(start: 0, end: widget.text.length)];

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(8),
    child: EdrakChatBox(
      controller: _text,
      holdToSend: widget.code,
      onSend: _nothing,
      onRecord: widget.canRecord ? _nothing : null,
    ),
  );
}
