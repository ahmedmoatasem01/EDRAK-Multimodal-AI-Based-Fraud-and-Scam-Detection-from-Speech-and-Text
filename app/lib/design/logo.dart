import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'motion.dart';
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

/// The logo of the Welcome page: the alef grows from its foot, then the dot drops under it.
class EdrakLogoIntro extends StatelessWidget {
  const EdrakLogoIntro(this.played, {this.size = 96, super.key});

  /// From 0 to 1, the time of [EdrakWelcomeStep].
  final double played;
  final double size;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: EdrakColours.logoT0,
      borderRadius: BorderRadius.circular(size / 4),
      boxShadow: [EdrakShadows.logo.box],
    ),
    child: CustomPaint(size: Size.square(size), painter: _Intro(played)),
  );
}

/// The same shapes as `assets/icons/logo.svg`, in its square of 120.
class _Intro extends CustomPainter {
  const _Intro(this.played);

  final double played;

  static final _alef = Path()
    ..moveTo(51, 32.5)
    ..arcToPoint(const Offset(69, 32.5), radius: const Radius.circular(9))
    ..lineTo(66.8, 70.5)
    ..arcToPoint(const Offset(53.2, 70.5), radius: const Radius.circular(6.8))
    ..close();

  /// It falls 30, goes 4 too deep, comes back 2 too high, and rests. Each part has its own curve, as in CSS.
  static double _drop(double part) {
    final (from, to, inside) = switch (part) {
      < .55 => (-30.0, 4.0, part / .55),
      < .75 => (4.0, -2.0, (part - .55) / .2),
      _ => (-2.0, 0.0, (part - .75) / .25),
    };
    return from + (to - from) * EdrakMotions.welcomeDot.curve.transform(inside);
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 120);
    final alef = EdrakWelcomeStep.alef.at(played);
    final foot = _alef.getBounds().bottom;
    canvas
      ..save()
      ..translate(0, foot)
      ..scale(1, .15 + .85 * alef)
      ..translate(0, -foot)
      ..drawPath(
        _alef,
        Paint()..color = EdrakColours.logoStem.withValues(alpha: alef),
      )
      ..restore();

    const step = EdrakWelcomeStep.dot;
    final gone = played * EdrakWelcomeStep.total.inMilliseconds - step.start;
    final part = (gone / step.motion.duration.inMilliseconds).clamp(0.0, 1.0);
    canvas.drawCircle(
      Offset(60, 88 + _drop(part)),
      7.5,
      Paint()
        ..color = EdrakColours.logoDot.withValues(
          alpha: (part / .55).clamp(0.0, 1.0),
        ),
    );
  }

  @override
  bool shouldRepaint(_Intro old) => old.played != played;
}
