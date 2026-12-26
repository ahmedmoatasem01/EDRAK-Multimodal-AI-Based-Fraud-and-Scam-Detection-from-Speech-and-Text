import 'package:material_ui/material_ui.dart';

import 'design/theme.dart';
import 'features/system/app_guard.dart';
import 'router.dart';

class EdrakApp extends StatefulWidget {
  const EdrakApp({this.start = Routes.welcome, super.key});

  /// The first page.
  final String start;

  @override
  State<EdrakApp> createState() => _EdrakAppState();
}

class _EdrakAppState extends State<EdrakApp> {
  late final _router = edrakRouter(start: widget.start);

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp.router(
    title: 'EDRAK',
    debugShowCheckedModeBanner: false,
    theme: edrakTheme(),
    routerConfig: _router,
    builder: (_, page) => AppGuard(router: _router, child: page!),
  );
}
