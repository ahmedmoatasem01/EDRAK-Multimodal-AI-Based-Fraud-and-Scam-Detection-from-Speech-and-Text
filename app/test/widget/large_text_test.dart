import 'package:flutter_test/flutter_test.dart';

import '../goldens/screens.dart';
import 'small_phone.dart';

/// Every page with letters twice as large, on the smallest phone (task 3.3).
void main() {
  for (final state in screenStates) {
    testWidgets(
      '${state.name} with large text',
      (tester) => showOnPhone(tester, state, textSize: 2),
    );
  }
}
