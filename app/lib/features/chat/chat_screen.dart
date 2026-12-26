import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:edrak/data/backend_provider.dart';
import 'package:edrak/data/local/store.dart';
import 'package:edrak/data/local/store_data.dart';
import 'package:edrak/data/models/phone_message.dart';
import 'package:edrak/data/models/rest.dart';
import 'package:edrak/design/motion.dart';
import 'package:edrak/design/tokens.dart';
import 'package:edrak/design/typography.dart';
import 'package:edrak/design/wallpaper.dart';
import 'package:edrak/design/widgets/chat_box.dart';
import 'package:edrak/design/widgets/enter.dart';
import 'package:edrak/design/widgets/pills.dart';
import 'package:edrak/design/widgets/snackbar.dart';
import 'package:edrak/design/widgets/typing_dots.dart';
import 'package:edrak/features/chat/chat_entries.dart';
import 'package:edrak/features/chat/chat_header.dart';
import 'package:edrak/features/chat/chat_line_view.dart';
import 'package:edrak/features/chat/note_player.dart';
import 'package:edrak/features/protection/warning_place.dart';
import 'package:edrak/features/shell/edges.dart';
import 'package:edrak/features/shell/offline_line.dart';
import 'package:edrak/features/shell/times.dart';
import 'package:edrak/router.dart';
import 'package:edrak/texts.dart';

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen(this.conversationId, {super.key});

  final String conversationId;

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen>
    with WidgetsBindingObserver {
  final _text = EdrakMessageController();
  final _scroll = ScrollController();
  late final Store _store = ref.read(storeProvider.notifier);

  /// What was here when the page opened does not come in with a movement.
  Set<String>? _old;
  DateTime? _saidTyping;

  String get _id => widget.conversationId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _text.addListener(_onText);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => _markSeen();

  /// Read means that the person could see it: this page is in front, and so is the app.
  void _markSeen() {
    if (!mounted || !(ModalRoute.isCurrentOf(context) ?? true)) return;
    final app = WidgetsBinding.instance.lifecycleState;
    if (app != null && app != AppLifecycleState.resumed) return;
    _store.markSeen(_id);
  }

  /// Says "typing" again every few seconds, because the other phone lets it end by itself.
  void _onText() {
    final now = ref.read(clockProvider)();
    if (_text.text.trim().isEmpty) {
      if (_saidTyping != null) _store.typing(_id, on: false);
      _saidTyping = null;
    } else if (_saidTyping == null ||
        now.difference(_saidTyping!) > const Duration(seconds: 3)) {
      _saidTyping = now;
      _store.typing(_id, on: true);
    }
  }

  void _send() {
    final text = _text.text.trim();
    if (text.isEmpty) return;
    _store.send(_id, text);
    _text.clear();
    if (_scroll.hasClients) {
      final motion = EdrakMotions.fade.of(context);
      unawaited(
        _scroll.animateTo(0, duration: motion.duration, curve: motion.curve),
      );
    }
  }

  void _later() => context.push(Routes.chatMenu);

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(storeProvider);
    final chat = data.chats[_id] ?? Chat(_id);
    final person = data.personOf(chat);
    final entries = entriesOf(chat);
    if (_old == null && data.chats.containsKey(_id)) {
      _old = {for (final entry in entries) entry.key};
    }
    if (chat.unread > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _markSeen());
    }
    final gone = data.gone.contains(chat.accountId);
    final failed = ref.watch(notePlayerProvider.select((play) => play.failed));
    return Scaffold(
      backgroundColor: EdrakColours.bgChat,
      body: EdrakWallpaper(
        child: Column(
          children: [
            Expanded(
              child: LayoutBuilder(
                builder: (context, box) => Column(
                  children: [
                    Expanded(child: _messages(chat, person, data, gone: gone)),
                    _warning(chat, box.maxHeight),
                  ],
                ),
              ),
            ),
            if (data.loaded && !data.online) const OfflineLine(),
            if (failed)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                child: EdrakSnackbar(
                  Texts.noConnection,
                  action: Texts.ok,
                  onAction: ref.read(notePlayerProvider.notifier).stop,
                ),
              ),
            _bottom(gone: gone),
          ],
        ),
      ),
    );
  }

  Widget _messages(
    Chat chat,
    Contact? person,
    StoreData data, {
    required bool gone,
  }) => Stack(
    children: [
      Positioned.fill(child: _list(chat, entriesOf(chat))),
      Positioned(
        top: 0,
        left: 0,
        right: 0,
        child: ChatHeader(
          person: person,
          chat: chat,
          onBack: () =>
              context.canPop() ? context.pop() : context.go(Routes.chats),
          onPerson: _later,
          onCall: gone ? null : () => context.push(Routes.call),
          onMore: _later,
        ),
      ),
    ],
  );

  /// With large text and an open keyboard the card can be higher than the place that is left. Then it scrolls.
  Widget _warning(Chat chat, double place) {
    final most = max(0.0, place - ChatHeader.heightOf(context));
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: most),
      child: SingleChildScrollView(
        // The shadow of the card is larger than the card.
        clipBehavior: most > 400 ? Clip.none : Clip.hardEdge,
        child: WarningPlace(
          chat: chat,
          onBlock: () => context.push(Routes.block),
          onHelp: () => context.push(Routes.help(_id)),
          onDetails: () => context.push(Routes.details),
        ),
      ),
    );
  }

  Widget _list(Chat chat, List<ChatEntry> entries) {
    final now = ref.watch(clockProvider)();
    final count = entries.length;
    return ListView.builder(
      controller: _scroll,
      // The newest is number 0, so a chat of 5,000 messages opens at its end at once.
      reverse: true,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.fromLTRB(
        12,
        ChatHeader.heightOf(context) + 8,
        12,
        10,
      ),
      itemCount: count,
      findChildIndexCallback: (key) {
        final index = entries.lastIndexWhere(
          (entry) => entry.key == (key as ValueKey<String>).value,
        );
        return index < 0 ? null : count - 1 - index;
      },
      itemBuilder: (context, index) {
        final place = count - 1 - index;
        final entry = entries[place];
        // Without this, a message would come in again each time it scrolls into view.
        final isNew = _old?.add(entry.key) ?? false;
        return EdrakEnter(
          key: ValueKey(entry.key),
          motion: EdrakMotions.bubbleIn,
          play: isNew,
          child: Padding(
            padding: EdgeInsets.only(top: place == 0 ? 0 : EdrakSpace.s8),
            child: switch (entry) {
              DayEntry(:final day) => Padding(
                padding: const EdgeInsets.only(bottom: EdrakSpace.s6),
                child: Center(child: EdrakDayChip(dayName(day, now))),
              ),
              LineEntry(:final line) => ChatLineView(chat: chat, line: line),
              CautionEntry(:final text) => Center(
                child: EdrakCautionPill(text),
              ),
              TypingEntry() => const _TypingBubble(),
            },
          ),
        );
      },
    );
  }

  Widget _bottom({required bool gone}) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        12,
        6,
        12,
        keyboard ? EdrakSpace.s8 : bottomEdge(context, 22),
      ),
      child: gone
          ? Container(
              constraints: const BoxConstraints(
                minHeight: EdrakTouch.minTarget,
              ),
              alignment: Alignment.center,
              child: Text(
                Texts.accountDeleted,
                textAlign: TextAlign.center,
                style: EdrakType.note400.copyWith(color: EdrakColours.ink2),
              ),
            )
          : EdrakChatBox(
              controller: _text,
              maxLength: SendMessage.maxLength,
              onSend: _send,
              onRecord: () => context.push(Routes.record),
            ),
    );
  }
}

class _TypingBubble extends StatelessWidget {
  const _TypingBubble();

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    heightFactor: 1,
    child: Semantics(
      label: Texts.typing,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: EdrakSpace.s16,
          vertical: EdrakSpace.s16,
        ),
        decoration: const BoxDecoration(
          color: EdrakColours.inBg,
          borderRadius: EdrakRadius.bubbleTheirs,
        ),
        child: const EdrakTypingDots(),
      ),
    ),
  );
}
