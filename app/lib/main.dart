import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'design/typography.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  registerFontLicence();
  runApp(const ProviderScope(child: EdrakApp()));
}
