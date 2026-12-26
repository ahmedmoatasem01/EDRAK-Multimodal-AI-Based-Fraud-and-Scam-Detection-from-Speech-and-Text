import 'dart:math';

/// How many refreshes of a screen with [hz] got no new picture. [ready] is the moment of each picture in microseconds,
/// while something moves without a pause.
int lateRefreshes(List<int> ready, double hz) {
  var late = 0;
  for (var i = 1; i < ready.length; i++) {
    final refreshes = ((ready[i] - ready[i - 1]) * hz / 1000000).round();
    late += max(0, refreshes - 1);
  }
  return late;
}
