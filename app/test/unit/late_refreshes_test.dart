import 'package:flutter_test/flutter_test.dart';

import '../late_refreshes.dart';

void main() {
  List<int> pictures(List<double> gaps) {
    var at = 0.0;
    return [0, for (final gap in gaps) (at += gap * 1000).round()];
  }

  test('a screen that always gets its picture has no late one', () {
    expect(lateRefreshes(pictures([16.7, 16.6, 16.7, 16.7]), 60), 0);
    // A little earlier or later is not seen.
    expect(lateRefreshes(pictures([13, 20, 15, 19]), 60), 0);
    expect(lateRefreshes(pictures([8.3, 8.4, 8.3]), 120), 0);
    expect(lateRefreshes([], 60), 0);
  });

  test('each refresh without a picture counts', () {
    expect(lateRefreshes(pictures([16.7, 33.4, 16.7]), 60), 1);
    expect(lateRefreshes(pictures([16.7, 100, 16.7]), 60), 5);
    // The same pictures are too slow for a faster screen.
    expect(lateRefreshes(pictures([16.7, 16.7]), 120), 2);
  });
}
