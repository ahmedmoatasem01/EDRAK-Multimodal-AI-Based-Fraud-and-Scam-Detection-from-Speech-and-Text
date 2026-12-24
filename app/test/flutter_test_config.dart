import 'dart:async';
import 'dart:io';

import 'package:alchemist/alchemist.dart';
import 'package:edrak/design/theme.dart';

/// The pictures are made and compared on Linux only, because Windows draws
/// letters slightly differently (docs/PLAN.md, phase 1).
Future<void> testExecutable(FutureOr<void> Function() testMain) =>
    AlchemistConfig.runWithConfig(
      config: AlchemistConfig(
        theme: edrakTheme(),
        platformGoldensConfig: PlatformGoldensConfig(
          enabled: Platform.isLinux,
          platforms: {HostPlatform.linux},
          filePathResolver: (name, _) => 'goldens/$name.png',
        ),
        ciGoldensConfig: const CiGoldensConfig(enabled: false),
      ),
      run: () async => testMain(),
    );
