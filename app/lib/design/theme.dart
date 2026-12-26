import 'package:material_ui/material_ui.dart';

import 'tokens.dart';
import 'typography.dart';

/// Only what Material widgets need so that they do not bring their own look.
/// EDRAK is always dark.
ThemeData edrakTheme() => ThemeData(
  brightness: Brightness.dark,
  fontFamily: EdrakType.family,
  scaffoldBackgroundColor: EdrakColours.ground,
  canvasColor: EdrakColours.ground,
  splashFactory: NoSplash.splashFactory,
  colorScheme: const ColorScheme.dark(
    primary: EdrakColours.accent,
    onPrimary: EdrakColours.accentInk,
    surface: EdrakColours.ground,
    onSurface: EdrakColours.ink,
    error: EdrakColours.warn,
    onError: EdrakColours.warnInk,
  ),
  textSelectionTheme: TextSelectionThemeData(
    cursorColor: EdrakColours.ink,
    selectionColor: EdrakColours.ink.withValues(alpha: .28),
    selectionHandleColor: EdrakColours.ink,
  ),
);
