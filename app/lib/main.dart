import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'data/local/on_phone.dart';
import 'design/typography.dart';
import 'features/join/signed_in.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  registerFontLicence();
  final container = ProviderContainer();
  final start = await firstPage(container.read(onPhoneProvider));
  runApp(
    UncontrolledProviderScope(
      container: container,
      child: EdrakApp(start: start),
    ),
  );
}
