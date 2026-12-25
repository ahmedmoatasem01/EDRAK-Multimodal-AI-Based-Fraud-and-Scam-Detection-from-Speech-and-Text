import 'package:edrak/design/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../goldens/screens.dart';

/// Shows [state] on a phone of [size]. The test fails by itself when something does not fit.
Future<void> showOnPhone(
  WidgetTester tester,
  ScreenState state, {
  Size size = const Size(320, 568),
  double textSize = 1,
  Future<void> Function()? then,
}) async {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textSize;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(
    MaterialApp(
      theme: edrakTheme(),
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            viewPadding: const EdgeInsets.only(top: 20),
            reduceMotion: true,
            alwaysUse24HourFormat: true,
          ),
          child: Builder(builder: state.builder),
        ),
      ),
    ),
  );
  // The size of an icon is known before it is read.
  await loadState(tester, state, pictures: Duration.zero);
  await then?.call();
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 1));
}
