import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:edrak/data/backend_provider.dart';
import 'package:edrak/data/local/store.dart';
import 'package:edrak/data/local/store_data.dart';
import 'package:edrak/data/models/decision.dart';
import 'package:edrak/data/models/phone_message.dart';
import 'package:edrak/data/models/rest.dart';
import 'package:edrak/data/models/server_message.dart';
import 'package:edrak/design/motion.dart';
import 'package:edrak/design/tokens.dart';
import 'package:edrak/design/typography.dart';
import 'package:edrak/design/wallpaper.dart';
import 'package:edrak/design/widgets/chat_box.dart';
import 'package:edrak/design/widgets/enter.dart';
import 'package:edrak/design/widgets/pills.dart';
import 'package:edrak/design/widgets/press.dart';
import 'package:edrak/design/widgets/snackbar.dart';
import 'package:edrak/design/widgets/typing_dots.dart';
import 'package:edrak/features/call/call_bar.dart';
import 'package:edrak/features/chat/chat_entries.dart';
import 'package:edrak/features/chat/chat_header.dart';
import 'package:edrak/features/chat/chat_line_view.dart';
import 'package:edrak/features/chat/chat_menus.dart';
import 'package:edrak/features/chat/note_player.dart';
import 'package:edrak/features/chat/note_recorder.dart';
import 'package:edrak/features/join/signed_in.dart';
import 'package:edrak/features/protection/code_guard.dart';
import 'package:edrak/features/protection/details_sheet.dart';
import 'package:edrak/features/protection/warning_place.dart';
import 'package:edrak/features/sandbox/test_payment_page.dart';
import 'package:edrak/features/shell/edges.dart';
import 'package:edrak/features/shell/offline_line.dart';
import 'package:edrak/features/shell/times.dart';
import 'package:edrak/platform/phone_access.dart';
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
  static const _undoTime = Duration(seconds: 6);

  final _text = EdrakMessageController();
  final _scroll = ScrollController();
  late final Store _store = ref.read(storeProvider.notifier);
  late final NoteRecorder _recorder;

  /// The name of my unsent note for the player.
  static const _draft = 'draft';

  /// The phone does not let EDRAK use the microphone.
  bool _refused = false;

  /// What was here when the page opened does not come in with a movement.
  Set<String>? _old;
  DateTime? _saidTyping;

  /// Somebody wants a code here, so a code in the chat box needs a hold.
  bool _wantsCode = false;

  /// "Horizon Bank blocked / Undo" stands for a while, then "You blocked Horizon Bank."
  Timer? _undo;

  /// A request that did not reach the server.
  String? _problem;

  String get _id => widget.conversationId;

  @override
  void initState() {
    super.initState();
    _recorder = ref.read(noteRecorderProvider.notifier);
    WidgetsBinding.instance.addObserver(this);
    _text.addListener(_onText);
    ref.listenManual(
      storeProvider.select((data) => data.online),
      (_, online) => online ? unawaited(_store.lookAt(_id)) : null,
      fireImmediately: true,
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    // Not while the page is taken down: it would change what other pages show.
    scheduleMicrotask(() => _recorder.leave(_id));
    _undo?.cancel();
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _markSeen();
    // Nobody should be recorded who does not see it.
    if (state == AppLifecycleState.paused) unawaited(_recorder.stop());
  }

  /// Read means that the person could see it: this page is in front, and so is the app.
  void _markSeen() {
    if (!mounted || !(ModalRoute.isCurrentOf(context) ?? true)) return;
    final app = WidgetsBinding.instance.lifecycleState;
    if (app != null && app != AppLifecycleState.resumed) return;
    _store.markSeen(_id);
  }

  /// Says "typing" again every few seconds, because the other phone lets it end by itself.
  void _onText() {
    _lookForCode();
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

  void _lookForCode() {
    final codes = _wantsCode ? codesIn(_text.text) : const <TextRange>[];
    if (codes.isEmpty == _text.marks.isEmpty) {
      _text.marks = codes;
    } else {
      setState(() => _text.marks = codes);
    }
  }

  Future<void> _block(Contact person, {Decision? from}) async {
    FocusScope.of(context).unfocus();
    unawaited(_recorder.cancel());
    _undo?.cancel();
    setState(() {
      _problem = null;
      _undo = Timer(_undoTime, () => setState(() => _undo = null));
    });
    try {
      await _store.block(person.accountId, from: from);
    } on Exception catch (error) {
      if (!mounted) return;
      _endUndo();
      setState(() => _problem = problemText(error));
    }
  }

  Future<void> _unblock(Contact person) async {
    _endUndo();
    setState(() => _problem = null);
    try {
      await _store.unblock(person.accountId);
    } on Exception catch (error) {
      if (mounted) setState(() => _problem = problemText(error));
    }
  }

  void _endUndo() {
    _undo?.cancel();
    setState(() => _undo = null);
  }

  void _send() {
    final text = _text.text.trim();
    if (text.isEmpty) return;
    _store.send(_id, text);
    _text.clear();
    _toNewest();
  }

  Future<void> _record() async {
    ref.read(notePlayerProvider.notifier).stop();
    FocusScope.of(context).unfocus();
    final start = await _recorder.start(_id);
    if (!mounted) return _recorder.leave(_id);
    setState(() => _refused = start == RecordStart.refused);
  }

  void _toNewest() {
    if (_scroll.hasClients) {
      final motion = EdrakMotions.fade.of(context);
      unawaited(
        _scroll.animateTo(0, duration: motion.duration, curve: motion.curve),
      );
    }
  }

  /// "Not a scam" closes the card. The level stays, as after the cross.
  void _details(Decision decision) => unawaited(
    showDetails(context, decision, onNotScam: () => _store.hideWarning(_id)),
  );

  void _openPerson(Contact? person) {
    if (person == null) return;
    context.push(Routes.person(person.accountId)).ignore();
  }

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
    final wantsCodeNow = wantsCode(chat.current);
    if (wantsCodeNow != _wantsCode) {
      _wantsCode = wantsCodeNow;
      // The text of the box may already hold the code.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _lookForCode();
      });
    }
    final gone = data.gone.contains(chat.accountId);
    final noteProblem = ref.watch(
      notePlayerProvider.select((play) => play.problem),
    );
    return Scaffold(
      backgroundColor: EdrakColours.bgChat,
      body: EdrakWallpaper(
        child: Column(
          children: [
            Expanded(
              child: LayoutBuilder(
                builder: (context, box) => Column(
                  children: [
                    Expanded(
                      child: _messages(chat, entries, person, data, gone: gone),
                    ),
                    _warning(chat, person, box.maxHeight),
                  ],
                ),
              ),
            ),
            if (data.loaded && !data.online) const OfflineLine(),
            if (_problem != null || noteProblem != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                child: EdrakSnackbar(
                  switch (noteProblem) {
                    NoteProblem.other => Texts.wentWrong,
                    null => _problem!,
                    _ => Texts.noConnection,
                  },
                  action: Texts.ok,
                  onAction: () {
                    if (noteProblem != null) {
                      ref.read(notePlayerProvider.notifier).stop();
                    }
                    setState(() => _problem = null);
                  },
                ),
              ),
            if (_refused)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                child: EdrakSnackbar(
                  Texts.noMicrophone,
                  action: Texts.settings,
                  onAction: () {
                    setState(() => _refused = false);
                    unawaited(
                      ref
                          .read(phoneAccessProvider)
                          .openSettings(Access.microphone),
                    );
                  },
                ),
              ),
            _bottom(person, gone: gone),
          ],
        ),
      ),
    );
  }

  Widget _messages(
    Chat chat,
    List<ChatEntry> entries,
    Contact? person,
    StoreData data, {
    required bool gone,
  }) => Stack(
    children: [
      Positioned.fill(child: _list(chat, entries)),
      Positioned(
        top: 0,
        left: 0,
        right: 0,
        child: Column(
          children: [
            ChatHeader(
              person: person,
              chat: chat,
              onBack: () =>
                  context.canPop() ? context.pop() : context.go(Routes.chats),
              onPerson: () => _openPerson(person),
              onCall: gone || (person?.blocked ?? false)
                  ? null
                  : () => _store.startCall(_id),
              onMore: () {
                if (person == null) return;
                showChatMenu(
                  context,
                  chat: chat,
                  person: person,
                  onBlock: gone
                      ? null
                      : () => unawaited(
                          person.blocked ? _unblock(person) : _block(person),
                        ),
                ).ignore();
              },
            ),
            const CallBar(margin: EdgeInsets.fromLTRB(12, 8, 12, 0)),
          ],
        ),
      ),
    ],
  );

  /// With large text and an open keyboard the card can be higher than the place that is left. Then it scrolls.
  Widget _warning(Chat chat, Contact? person, double place) {
    final most = max(0.0, place - ChatHeader.heightOf(context));
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: most),
      child: SingleChildScrollView(
        // The shadow of the card is larger than the card.
        clipBehavior: most > 400 ? Clip.none : Clip.hardEdge,
        child: WarningPlace(
          chat: chat,
          blocked: person?.blocked ?? false,
          onBlock: () {
            if (person != null) unawaited(_block(person, from: chat.current));
          },
          onHelp: () => context.push(Routes.help(_id)),
          onDetails: () => _details(chat.current!),
        ),
      ),
    );
  }

  Widget _list(Chat chat, List<ChatEntry> entries) {
    final now = ref.watch(clockProvider)();
    final count = entries.length;
    late final places = placesOf(entries);
    return ListView.builder(
      controller: _scroll,
      // The newest is number 0, so a chat of 5,000 messages opens at its end at once.
      reverse: true,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.fromLTRB(
        12,
        ChatHeader.heightOf(context) + 8 + (CallBar.shows(ref) ? 56 : 0),
        12,
        10,
      ),
      itemCount: count,
      findChildIndexCallback: (key) {
        final place = places((key as ValueKey<String>).value);
        return place == null ? null : count - 1 - place;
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
            // The space around a caution belongs to it, so that it can be met.
            padding: EdgeInsets.only(
              top: place == 0 || entry is CautionEntry
                  ? 0
                  : entries[place - 1] is CautionEntry
                  ? EdrakSpace.s2
                  : EdrakSpace.s8,
            ),
            child: switch (entry) {
              DayEntry(:final day) => Padding(
                padding: const EdgeInsets.only(bottom: EdrakSpace.s6),
                child: Center(child: EdrakDayChip(dayName(day, now))),
              ),
              LineEntry(:final line) => ChatLineView(chat: chat, line: line),
              CautionEntry(:final text, :final decision) => Center(
                child: EdrakCautionPill(
                  text,
                  around: EdgeInsets.only(
                    top: place == 0 ? 0 : EdrakSpace.s8,
                    bottom: place == count - 1 ? 0 : EdrakSpace.s6,
                  ),
                  onDetails: () => _details(decision),
                ),
              ),
              TypingEntry() => const _TypingBubble(),
            },
          ),
        );
      },
    );
  }

  Widget _recordBox(NoteDraft draft) {
    final play = ref.watch(
      notePlayerProvider.select((play) => play.noteId == _draft ? play : null),
    );
    final player = ref.read(notePlayerProvider.notifier);
    final at = play?.at ?? Duration.zero;
    return EdrakRecordBox(
      recording: draft.recording,
      bars: noteBars,
      time: draft.recording
          // Not rounded up: "0:01" comes after one second.
          ? lengthOf(draft.length.inSeconds)
          : lengthOf((draft.length - at).inMilliseconds / 1000),
      playing: play?.playing ?? false,
      played: at.inMilliseconds / draft.length.inMilliseconds.clamp(1, 1 << 31),
      onCancel: () {
        if (play != null) player.stop();
        unawaited(_recorder.cancel());
      },
      onStop: _recorder.stop,
      onPlay: CallBar.shows(ref)
          ? null
          : () => player.toggle(
              VoiceNote(noteId: _draft, durationS: draft.seconds),
              sound: draft.sound,
            ),
      onSend: draft.longEnough
          ? () {
              if (play != null) player.stop();
              unawaited(_recorder.send());
              _toNewest();
            }
          : null,
    );
  }

  Widget _bottom(Contact? person, {required bool gone}) {
    final draft = ref.watch(noteRecorderProvider);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        12,
        _text.marks.isEmpty ? 6 : 2,
        12,
        keyboard ? EdrakSpace.s8 : bottomEdge(context, 22),
      ),
      child: gone
          ? const _InsteadOfBox(Texts.accountDeleted)
          : person != null && person.blocked
          ? _undo != null
                ? EdrakEnter(
                    key: const ValueKey('undo'),
                    motion: EdrakMotions.fade,
                    child: EdrakSnackbar(
                      Texts.blocked(person.name),
                      action: Texts.undo,
                      onAction: () => _unblock(person),
                    ),
                  )
                : _InsteadOfBox(
                    Texts.youBlocked(person.name),
                    action: Texts.unblock,
                    onAction: () => _unblock(person),
                  )
          : draft?.chatId == _id
          ? _recordBox(draft!)
          : EdrakChatBox(
              controller: _text,
              maxLength: SendMessage.maxLength,
              holdToSend: _text.marks.isNotEmpty,
              onSend: _send,
              // A call uses the microphone already (rule R4).
              onRecord: CallBar.shows(ref) ? null : _record,
              onTestPayment: ref.watch(pilotProvider)
                  ? () => context.push(Routes.testPayment(_id)).ignore()
                  : null,
            ),
    );
  }
}

/// Where nothing can be written.
class _InsteadOfBox extends StatelessWidget {
  const _InsteadOfBox(this.text, {this.action, this.onAction});

  final String text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final action = this.action;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: EdrakTouch.minTarget),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Flexible(
            child: Text(
              text,
              textAlign: TextAlign.center,
              style: EdrakType.note400.copyWith(color: EdrakColours.ink2),
            ),
          ),
          if (action != null)
            EdrakPress(
              onTap: onAction,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: EdrakSpace.s14),
                child: Text(
                  action,
                  style: EdrakType.note500.copyWith(
                    fontWeight: FontWeight.w600,
                    color: EdrakColours.ink,
                  ),
                ),
              ),
            ),
        ],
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
