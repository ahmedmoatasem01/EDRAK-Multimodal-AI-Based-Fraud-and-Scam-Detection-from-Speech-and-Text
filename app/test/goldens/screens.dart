import 'package:edrak/features/welcome/welcome_screen.dart';
import 'package:flutter/widgets.dart';

/// A whole page in one state. [approved] is its picture in `design/ui_handoff/screens`, if it has one.
class ScreenState {
  const ScreenState(this.name, this.builder, {this.approved});

  final String name;
  final WidgetBuilder builder;
  final String? approved;
}

void _nothing() {}

final screenStates = <ScreenState>[
  ScreenState(
    'screen_welcome',
    (_) => const WelcomeScreen(onGoogle: _nothing, onEmail: _nothing),
    approved: '01_welcome',
  ),
  ScreenState(
    'screen_welcome_problem',
    (_) => const WelcomeScreen(
      onGoogle: _nothing,
      onEmail: _nothing,
      problem: 'No connection. Try again.',
    ),
  ),
];
