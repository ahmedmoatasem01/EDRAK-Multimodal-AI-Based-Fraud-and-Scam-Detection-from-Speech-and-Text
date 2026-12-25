import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../texts.dart';
import 'tokens.dart';

/// The icons of the approved screens, copied from `design/ui_handoff/html`.
/// All are drawn on a 24 x 24 grid.
enum EdrakIcons {
  mark(_mark, filled: true),
  plus('<path d="M12 5v14M5 12h14"/>'),
  search('<circle cx="11" cy="11" r="6.5"/><path d="M16 16l4 4"/>'),
  microphone(
    '<rect x="9" y="3" width="6" height="11" rx="3"/>'
    '<path d="M5.5 11a6.5 6.5 0 0 0 13 0M12 17.5V21"/>',
  ),
  microphoneOff(
    '<rect x="9" y="3" width="6" height="11" rx="3"/>'
    '<path d="M5.5 11a6.5 6.5 0 0 0 13 0M12 17.5V21"/><path d="M4 4l16 16"/>',
  ),
  chat(
    '<path d="M20 11.5c0 4.1-3.6 7.5-8 7.5-1.1 0-2.2-.2-3.1-.6L4 19.5l1.2-3.6'
    'C4.4 14.7 4 13.2 4 11.5 4 7.4 7.6 4 12 4s8 3.4 8 7.5z"/>',
  ),
  phone('<path d="$_phone"/>'),
  endCall('<path transform="rotate(135 12 12)" d="$_phone"/>', filled: true),
  shield(
    '<path d="M12 3l7 3v5.5c0 4.4-3 8.1-7 9.5-4-1.4-7-5.1-7-9.5V6l7-3z"/>',
  ),
  pencil(
    '<path d="M4 20h4L18.5 9.5a2.1 2.1 0 0 0-3-3L5 17v3z"/>'
    '<path d="M14 8l2.5 2.5"/>',
  ),
  keypad(
    '<circle cx="6" cy="5" r="1.6"/><circle cx="12" cy="5" r="1.6"/>'
    '<circle cx="18" cy="5" r="1.6"/><circle cx="6" cy="11" r="1.6"/>'
    '<circle cx="12" cy="11" r="1.6"/><circle cx="18" cy="11" r="1.6"/>'
    '<circle cx="6" cy="17" r="1.6"/><circle cx="12" cy="17" r="1.6"/>'
    '<circle cx="18" cy="17" r="1.6"/><circle cx="12" cy="22" r="1.4"/>',
    filled: true,
  ),
  callIn('<path d="M17 7L7 17M15 17H7V9"/>', stroke: 2),
  callOut('<path d="M7 17L17 7M9 7h8v8"/>', stroke: 2),
  callMissed('<path d="M4 8l6 6 4-4 6 6"/>', stroke: 2),
  back('<path d="M15 5l-7 7 7 7"/>', stroke: 2),
  down('<path d="M6 9l6 6 6-6"/>', stroke: 2),
  more(
    '<circle cx="12" cy="5" r="1.6"/><circle cx="12" cy="12" r="1.6"/>'
    '<circle cx="12" cy="19" r="1.6"/>',
    filled: true,
  ),
  close('<path d="M6 6l12 12M18 6L6 18"/>', stroke: 2),

  /// One tick, taken from [read].
  sent('<path d="M6.5 12.5l4 4L19 8"/>', stroke: 2),
  read('<path d="M2.5 12.5l4 4L15 8M10.5 15.5l1 1L20 8"/>', stroke: 2),
  tick('<path d="M5 12.5l4.2 4.2L19 7"/>', stroke: 2.4),
  play('<path d="M8 5.5v13l10.5-6.5z"/>', filled: true),

  /// Not in the pictures: they show no recorder.
  stop('<rect x="6.5" y="6.5" width="11" height="11" rx="2"/>', filled: true),

  /// Not in the pictures: they show no voice note while it plays.
  pause(
    '<rect x="7" y="5.5" width="3.6" height="13" rx="1"/>'
    '<rect x="13.4" y="5.5" width="3.6" height="13" rx="1"/>',
    filled: true,
  ),
  send(
    '<path d="M3.4 20.4l17.45-7.48a1 1 0 0 0 0-1.84L3.4 3.6a.99.99 0 0 0-1.39'
    '.91L2 9.12c0 .5.37.93.87.99L17 12 2.87 13.88c-.5.07-.87.5-.87 1l.01 4.61'
    'c0 .71.73 1.2 1.39.91z"/>',
    filled: true,
  ),
  speaker(
    '<path d="M4 9.5h3.5L12 5.5v13l-4.5-4H4z"/>'
    '<path d="M15.5 9a4 4 0 0 1 0 6M18 6.5a7.5 7.5 0 0 1 0 11"/>',
  ),
  flag('<path d="M5 21V4M5 4h11l-2 4 2 4H5"/>');

  const EdrakIcons(this._body, {this.filled = false, this.stroke = 1.8});

  static const _mark =
      '<path d="M9.6 5.2a2.4 2.4 0 0 1 4.8 0l-.7 8.4a1.7 1.7 0 0 1-3.4 0z"/>'
      '<circle cx="12" cy="19" r="2.1"/>';
  static const _phone =
      'M6.6 3.5h2.6l1.4 4-2 1.3a11.5 11.5 0 0 0 6.6 6.6l1.3-2 4 1.4v2.6a2 2 0 '
      '0 1-2.1 2A16.5 16.5 0 0 1 4.6 5.6a2 2 0 0 1 2-2.1z';

  final String _body;
  final bool filled;
  final double stroke;

  String svg({double? stroke}) =>
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">'
      '${filled ? '<g>' : '<g fill="none" stroke="#000" stroke-width='
                '"${stroke ?? this.stroke}" stroke-linecap="round" '
                'stroke-linejoin="round">'}'
      '$_body</g></svg>';
}

class EdrakIcon extends StatelessWidget {
  const EdrakIcon(
    this.icon, {
    required this.color,
    this.size = 22,
    this.stroke,
    this.label,
    super.key,
  });

  final EdrakIcons icon;
  final Color color;
  final double size;

  /// Another line width than the icon's own.
  final double? stroke;

  /// Read aloud. Leave it out when a text beside the icon says the same.
  final String? label;

  @override
  Widget build(BuildContext context) {
    final picture = SvgPicture.string(
      icon.svg(stroke: stroke),
      width: size,
      height: size,
      colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
      excludeFromSemantics: true,
    );
    // Read in one breath with the texts beside it, not as a picture of its own.
    return label == null ? picture : Semantics(label: label, child: picture);
  }
}

/// The white seal beside a name. Only for people whose name was checked.
class EdrakSeal extends StatelessWidget {
  const EdrakSeal({this.size = 16, super.key});

  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    label: Texts.verified,
    child: CustomPaint(size: Size.square(size), painter: const _Seal()),
  );
}

class _Seal extends CustomPainter {
  const _Seal();

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..scale(size.width / 24)
      ..drawCircle(const Offset(12, 12), 9, Paint()..color = EdrakColours.seal)
      ..drawPath(
        Path()
          ..moveTo(8, 12.3)
          ..lineTo(10.7, 15)
          ..lineTo(16.2, 9.5),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = EdrakColours.sealInk,
      );
  }

  @override
  bool shouldRepaint(_Seal old) => false;
}
