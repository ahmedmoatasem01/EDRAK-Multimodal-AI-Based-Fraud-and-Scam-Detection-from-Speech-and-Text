import 'dart:async';
import 'dart:io';

import 'package:alchemist/alchemist.dart';
import 'package:edrak/design/theme.dart';
import 'package:edrak/design/tokens.dart';
import 'package:edrak/design/typography.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// The pictures are made and compared on Linux only, because Windows draws
/// letters slightly differently (docs/PLAN.md, phase 1).
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  // Without this, tests draw every letter as a wide box and nothing fits.
  TestWidgetsFlutterBinding.ensureInitialized();
  final loader = FontLoader(EdrakType.family)
    ..addFont(rootBundle.load('assets/fonts/ReadexPro-Variable.ttf'));
  await loader.load();
  await AlchemistConfig.runWithConfig(
    config: AlchemistConfig(
      theme: edrakTheme(),
      // On the ground of the app, and not on the blue of the package.
      goldenTestTheme: GoldenTestTheme(
        backgroundColor: EdrakColours.ground,
        borderColor: EdrakColours.fieldLine,
        nameTextStyle: EdrakType.label400,
      ),
      platformGoldensConfig: PlatformGoldensConfig(
        enabled: Platform.isLinux,
        platforms: {HostPlatform.linux},
        filePathResolver: (name, _) => 'pictures/$name.png',
      ),
      ciGoldensConfig: const CiGoldensConfig(enabled: false),
    ),
    run: () async => testMain(),
  );
}
