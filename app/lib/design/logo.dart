import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'tokens.dart';

/// The alef of the Arabic name, drawn as a "!", on its white tile.
class EdrakLogo extends StatelessWidget {
  const EdrakLogo({this.size = 96, super.key});

  final double size;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(size / 4),
      boxShadow: [EdrakShadows.logo.box],
    ),
    child: SvgPicture.asset(
      'assets/icons/logo.svg',
      width: size,
      height: size,
      semanticsLabel: 'EDRAK',
    ),
  );
}
