import 'package:edrak/design/theme.dart';
import 'package:material_ui/material_ui.dart';

/// One part in the middle of an empty page.
Widget host(Widget child, {bool less = false}) => MaterialApp(
  theme: edrakTheme(),
  builder: (context, page) => MediaQuery(
    data: MediaQuery.of(context).copyWith(reduceMotion: less),
    child: page!,
  ),
  home: Material(child: Center(child: child)),
);
