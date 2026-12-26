import 'package:flutter_test/flutter_test.dart';

import '../goldens/screens.dart';
import 'small_phone.dart';

/// Every picture on the smallest phone: 320 by 568 points (task 3.2).
void main() {
  for (final state in screenStates) {
    testWidgets('${state.name} fits', (tester) => showOnPhone(tester, state));
  }
}
