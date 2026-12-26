import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'data/local/on_phone.dart';
import 'data/local/phone_files.dart';
import 'design/typography.dart';
import 'features/join/signed_in.dart';
import 'platform/sound_files.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  registerFontLicence();
  final container = ProviderContainer();
  try {
    await container.read(phoneFilesProvider).prepare();
  } on Exception {
    // An iPhone that was not unlocked since it was switched on. The next start tries again.
  }
  await container.read(soundFilesProvider).clear();
  final start = await firstPage(container.read(onPhoneProvider));
  runApp(
    UncontrolledProviderScope(
      container: container,
      child: EdrakApp(start: start),
    ),
  );
}
