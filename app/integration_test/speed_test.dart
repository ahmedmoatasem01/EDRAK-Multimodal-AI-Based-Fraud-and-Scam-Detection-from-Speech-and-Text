import 'dart:math' show max;
import 'dart:ui' show FramePhase;

import 'package:edrak/data/backend_provider.dart';
import 'package:edrak/data/local/on_phone.dart';
import 'package:edrak/data/local/store.dart';
import 'package:edrak/data/local/store_data.dart';
import 'package:edrak/data/models/values.dart';
import 'package:edrak/design/theme.dart';
import 'package:edrak/features/call/call_screen.dart';
import 'package:edrak/features/chat/chat_screen.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';

import '../test/late_refreshes.dart';
import '../test/long_chat.dart';
import '../test/picture_data.dart';
import '../test/still_store.dart';

/// Task 3.5: fewer than 1 % late frames in a chat of 5,000 messages and in a call. Only a real phone counts:
/// `flutter drive --profile --driver=integration_test/speed_driver.dart --target=integration_test/speed_test.dart -d <device>`
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized()
    ..framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  /// Draws without a pause while [work] runs, so that every refresh of the screen has to bring a new picture. Late is a
  /// refresh that brings none. The time of the drawing alone would not say it: on some phones it contains the waiting
  /// for the screen.
  Future<void> measure(
    WidgetTester tester,
    String name,
    Future<void> Function() work,
  ) async {
    final frames = <FrameTiming>[];
    void add(List<FrameTiming> timings) => frames.addAll(timings);
    // The numbers come in parcels, once a second.
    await _wait(1500);
    final always = Ticker((_) {})..start();
    await _wait(300);
    SchedulerBinding.instance.addTimingsCallback(add);
    final from = DateTime.now();
    await work();
    await _wait(1500);
    SchedulerBinding.instance.removeTimingsCallback(add);
    always.dispose();

    final rate = tester.view.display.refreshRate;
    final ready = [
      for (final one in frames)
        one.timestampInMicroseconds(FramePhase.rasterFinish),
    ];
    final late = lateRefreshes(ready, rate);

    double worst(Duration Function(FrameTiming one) of, [double part = 1]) {
      final all = [for (final one in frames) of(one).inMicroseconds]..sort();
      return all[((all.length - 1) * part).round()] / 1000;
    }

    final result = {
      'frames': frames.length,
      'seconds': DateTime.now().difference(from).inSeconds,
      'screen_hz': rate,
      'late': late,
      'late_percent': 100 * late / (frames.length + late),
      'build_ms_middle': worst((one) => one.buildDuration, .5),
      'build_ms_99': worst((one) => one.buildDuration, .99),
      'build_ms_worst': worst((one) => one.buildDuration),
      'raster_ms_middle': worst((one) => one.rasterDuration, .5),
      'raster_ms_99': worst((one) => one.rasterDuration, .99),
      'raster_ms_worst': worst((one) => one.rasterDuration),
    };
    (binding.reportData ??= {})[name] = result;
    // Only numbers, for whoever runs it.
    // ignore: avoid_print
    print('SPEED $name $result');
    // A debug build is slow by nature, and an emulator is not a phone.
    if (kProfileMode && const bool.fromEnvironment('SPEED_COUNTS')) {
      expect(frames.length, greaterThan(100), reason: name);
      expect(result['late_percent'], lessThan(1), reason: name);
    }
  }

  Future<_LiveStore> open(
    WidgetTester tester,
    StoreData data,
    Widget page,
  ) async {
    final store = _LiveStore(data);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          onPhoneProvider.overrideWithValue(MemoryPhone()),
          storeProvider.overrideWith(() => store),
          clockProvider.overrideWithValue(DateTime.now),
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: edrakTheme(),
          home: page,
        ),
      ),
    );
    await _wait(1500);
    return store;
  }

  testWidgets('a chat of 5,000 messages', (tester) async {
    final store = await open(tester, longChat(), const ChatScreen('chat-bank'));
    final list = find.byType(Scrollable).first;
    Future<void> swipe(double by) async {
      await tester.fling(list, Offset(0, by), 3000);
      await _wait(700);
    }

    await measure(tester, 'chat_scroll', () async {
      for (var i = 0; i < 12; i++) {
        await swipe(400);
      }
      for (var i = 0; i < 6; i++) {
        await swipe(-400);
      }
    });
    await measure(tester, 'chat_new_messages', () async {
      for (var seq = 5001; seq <= 5020; seq++) {
        store.message(seq);
        await _wait(300);
        store.decided(seq);
        await _wait(200);
      }
    });
    expect(tester.takeException(), isNull);
  });

  testWidgets('a call, with a warning in it', (tester) async {
    final store = await open(
      tester,
      callOfThePicture(
        change: (call) => call.copyWith(connectedAt: DateTime.now()),
      ),
      const CallScreen(),
    );
    await measure(tester, 'call', () => _wait(6000));
    await measure(tester, 'call_warning', () async {
      for (var i = 0; i < 4; i++) {
        store.warn();
        await _wait(1500);
        store.hideCallWarning();
        await _wait(500);
      }
    });
    expect(tester.takeException(), isNull);
  });
}

/// The phone draws by itself in the meantime.
Future<void> _wait(int milliseconds) =>
    Future<void>.delayed(Duration(milliseconds: milliseconds));

/// The still store of the pictures, with news that the test sends.
class _LiveStore extends StillStore {
  _LiveStore(super.data);

  void _chat(Chat Function(Chat chat) change) => state = state.copyWith(
    chats: {...state.chats, 'chat-bank': change(state.chats['chat-bank']!)},
  );

  void message(int seq) => _chat(
    (chat) => chat.copyWith(
      lines: [...chat.lines, longLine(seq, DateTime.now(), seq)],
      seenUpTo: max(seq, chat.seenUpTo),
    ),
  );

  void decided(int seq) => _chat(
    (chat) => chat.copyWith(
      facts: {...chat.facts, 'e$seq': longFact(seq)},
      current: warning(
        seq: seq + 1,
        event: 'e$seq',
        level: seq.isEven ? Level.warn : Level.safe,
      ),
    ),
  );

  void warn() => state = state.copyWith(
    call: () => state.call!.copyWith(
      warning: warnedChat().chats['chat-bank']!.current,
      hidden: false,
    ),
  );
}
