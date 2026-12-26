import 'dart:math';

import 'package:flutter/widgets.dart';

/// The place of the clock and the camera at the top. The approved pictures were drawn for 47.
double topEdge(BuildContext context) =>
    max(24, MediaQuery.viewPaddingOf(context).top);

/// The space under the lowest part of a page: [usual] from the pictures, and more above the three system buttons of
/// Android, which are higher than the line for the gestures.
double bottomEdge(BuildContext context, double usual) {
  final edge = MediaQuery.viewPaddingOf(context).bottom;
  return edge > 40 ? edge + 8 : usual;
}
