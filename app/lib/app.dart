import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'design/tokens.dart';

class EdrakApp extends StatelessWidget {
  const EdrakApp({super.key});

  @override
  Widget build(BuildContext context) {
    return WidgetsApp(
      title: 'EDRAK',
      color: EdrakColours.ground,
      debugShowCheckedModeBanner: false,
      builder: (context, _) => const ColoredBox(
        color: EdrakColours.ground,
        child: Center(
          child: SizedBox.square(
            dimension: 96,
            child: SvgPicture(
              SvgAssetLoader('assets/icons/logo.svg'),
              semanticsLabel: 'EDRAK',
            ),
          ),
        ),
      ),
    );
  }
}
