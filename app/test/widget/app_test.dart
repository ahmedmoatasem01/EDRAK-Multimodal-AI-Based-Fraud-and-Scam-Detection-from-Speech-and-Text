import 'package:edrak/app.dart';
import 'package:edrak/design/logo.dart';
import 'package:edrak/design/tokens.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('the app opens on a black screen with the logo', (tester) async {
    await tester.pumpWidget(const EdrakApp());
    await tester.pumpAndSettle();
    expect(find.byType(SvgPicture), findsOneWidget);
    final ground = tester.widget<ColoredBox>(
      find
          .ancestor(
            of: find.byType(EdrakLogo),
            matching: find.byType(ColoredBox),
          )
          .first,
    );
    expect(ground.color, EdrakColours.ground);
  });
}
