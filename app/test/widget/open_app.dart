import 'package:edrak/app.dart';
import 'package:edrak/data/backend_provider.dart';
import 'package:edrak/data/fake/fake_backend.dart';
import 'package:edrak/data/fake/scripts.dart';
import 'package:edrak/data/local/on_phone.dart';
import 'package:edrak/data/local/store.dart';
import 'package:edrak/data/local/store_data.dart';
import 'package:edrak/data/models/values.dart';
import 'package:edrak/features/chat/links.dart';
import 'package:edrak/features/help/bank_number.dart';
import 'package:edrak/features/join/google_window.dart';
import 'package:edrak/features/profile/about_page.dart';
import 'package:edrak/features/sandbox/test_payment_page.dart';
import 'package:edrak/features/welcome/welcome_screen.dart';
import 'package:edrak/platform/note_microphone.dart';
import 'package:edrak/platform/note_speaker.dart';
import 'package:edrak/platform/phone_access.dart';
import 'package:edrak/platform/call_phone.dart';
import 'package:edrak/platform/pushes.dart';
import 'package:edrak/texts.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../still_store.dart';
import '../test_phone.dart';

/// The three sizes every page of phase 2 must work in: the phone of the pictures, a small one, and that with 200 % text.
const sizes = [
  (Size(390, 844), 1.0),
  (Size(360, 640), 1.0),
  (Size(360, 640), 2.0),
];

/// The whole app with the fake back end, on the clock of the test.
class OpenApp {
  OpenApp(this.tester, this.container);

  final WidgetTester tester;
  final ProviderContainer container;

  static Future<OpenApp> start(
    WidgetTester tester, {
    Script script = Script.normalChat,
    String at = '/chats',
    Size size = const Size(390, 844),
    double text = 1,
    OnPhone? phone,
    Future<bool> Function(String number)? dial,
    Future<bool> Function(Uri address)? openLink,
    NoteMicrophone? microphone,
    NoteSpeaker? speaker,
    Future<String?> Function()? google,
    PhoneAccess? access,
    bool pilot = false,
    Pushes? pushes,
    CallPhone? calls,
    FakeBackend? backend,
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          clockProvider.overrideWithValue(tester.binding.clock.now),
          onPhoneProvider.overrideWithValue(
            phone ?? MemoryPhone({'permissions_seen': '1'}),
          ),
          pilotProvider.overrideWithValue(pilot),
          if (backend != null) backendProvider.overrideWithValue(backend),
          if (pushes != null) pushesProvider.overrideWithValue(pushes),
          if (calls != null) callPhoneProvider.overrideWithValue(calls),
          versionProvider.overrideWith((_) => '0.1.0'),
          phoneAccessProvider.overrideWithValue(access ?? TestPhone()),
          if (dial != null) diallerProvider.overrideWithValue(dial),
          if (microphone != null)
            noteMicrophoneProvider.overrideWithValue(microphone),
          if (speaker != null) noteSpeakerProvider.overrideWithValue(speaker),
          linkOpenerProvider.overrideWithValue(
            openLink ?? (_) => throw StateError('EDRAK opened a link itself'),
          ),
          if (google != null) googleTokenProvider.overrideWithValue(google),
        ],
        child: const EdrakApp(),
      ),
    );
    await tester.pumpAndSettle();
    final welcome = tester.element(find.byType(WelcomeScreen));
    final container = ProviderScope.containerOf(welcome);
    container.read(scriptProvider.notifier).play(script);
    GoRouter.of(welcome).go(at);
    final app = OpenApp(tester, container);
    await app.wait();
    return app;
  }

  StoreData get data => container.read(storeProvider);
  FakeBackend get backend => container.read(backendProvider) as FakeBackend;

  Future<void> wait([Duration time = const Duration(seconds: 1)]) async {
    const step = Duration(milliseconds: 100);
    for (var gone = Duration.zero; gone < time; gone += step) {
      await tester.pump(step);
    }
  }

  Future<void> until(bool Function() reached, {int seconds = 240}) async {
    for (var i = 0; i < seconds * 10 && !reached(); i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(reached(), isTrue, reason: 'not reached in $seconds seconds');
  }

  Future<void> toTheEnd() => until(() => backend.finished.value);

  /// The page of a call shows its end for two seconds.
  Future<void> callIsOver() async {
    await until(() => data.call == null);
    await wait();
  }

  /// Says yes to the notice of a call, with a speech model or without one.
  Future<void> acceptNotice() async {
    final accept = find.text(Texts.accept);
    await tap(accept.evaluate().isEmpty ? find.text(Texts.continueOn) : accept);
  }

  /// Waits until somebody calls, and picks up.
  Future<void> answer() async {
    await until(
      () => find.bySemanticsLabel(Texts.answer).evaluate().isNotEmpty,
    );
    await wait();
    await tap(find.bySemanticsLabel(Texts.answer));
    await acceptNotice();
    await until(() => data.call!.state == CallState.connected);
    await wait();
  }

  Future<void> tap(Finder what) async {
    await tester.ensureVisible(what);
    await tester.pump();
    await tester.tap(what);
    await wait();
  }

  /// Ends all timers.
  Future<void> close() async {
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  }
}
