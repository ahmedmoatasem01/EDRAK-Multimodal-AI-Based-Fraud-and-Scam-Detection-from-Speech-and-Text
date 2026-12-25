import 'dart:io';
import 'dart:ui' as ui;

import 'package:alchemist/alchemist.dart';
import 'package:edrak/design/theme.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'screens.dart';

const _phone = Size(390, 844);

/// Picture tests of whole pages on Linux. `EDRAK_SCREENS=1 flutter test test/goldens/screens_test.dart` draws every page
/// beside its approved picture into `build/screens/`, on any computer. `EDRAK_SCREENS=screen_welcome,screen_call` draws two.
void main() {
  Widget still(Widget child) => Builder(
    builder: (context) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        size: _phone,
        // The iPhone the pictures were drawn for.
        viewPadding: const EdgeInsets.only(top: 47, bottom: 34),
        reduceMotion: true,
        alwaysUse24HourFormat: true,
      ),
      child: SizedBox.fromSize(size: _phone, child: child),
    ),
  );

  Future<void> load(WidgetTester tester, ScreenState state) async {
    for (var i = 0; i < 8; i++) {
      if (i == 4) {
        if (state.act == null) return;
        await state.act!(tester);
      }
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  final wanted = Platform.environment['EDRAK_SCREENS']?.split(',');
  for (final state in screenStates) {
    goldenTest(
      state.name,
      fileName: state.name,
      skip: !Platform.isLinux,
      constraints: BoxConstraints.tight(_phone),
      pumpBeforeTest: (tester) => load(tester, state),
      builder: () => still(Builder(builder: state.builder)),
    );

    testWidgets(
      '${state.name} beside its picture',
      skip:
          wanted == null ||
          !(wanted.contains('1') || wanted.contains(state.name)),
      (tester) async {
        final shadows = debugDisableShadows;
        debugDisableShadows = false;
        tester.view
          ..physicalSize = _phone
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final key = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: edrakTheme(),
              home: still(Builder(builder: state.builder)),
            ),
          ),
        );
        await load(tester, state);
        final box =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        await tester.runAsync(() async {
          final ours = await box.toImage();
          final recorder = ui.PictureRecorder();
          final canvas = Canvas(recorder)
            ..drawImage(ours, Offset.zero, Paint());
          var width = ours.width;
          if (state.approved case final name?) {
            final file = File('../design/ui_handoff/screens/$name.png');
            final codec = await ui.instantiateImageCodec(
              file.readAsBytesSync(),
            );
            final approved = (await codec.getNextFrame()).image;
            canvas.drawImage(approved, Offset(width + 10, 0), Paint());
            width += 10 + approved.width;
          }
          final both = await recorder.endRecording().toImage(
            width,
            ours.height,
          );
          final png = await both.toByteData(format: ui.ImageByteFormat.png);
          File('build/screens/${state.name}.png')
            ..createSync(recursive: true)
            ..writeAsBytesSync(png!.buffer.asUint8List());
        });
        debugDisableShadows = shadows;
      },
    );
  }
}
