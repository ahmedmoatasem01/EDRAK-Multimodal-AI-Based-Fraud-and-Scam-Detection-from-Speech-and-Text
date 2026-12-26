import 'package:flutter/widgets.dart';

import '../../design/tokens.dart';
import '../../design/widgets/call_circles.dart';
import '../../design/widgets/call_dock.dart';
import '../../design/widgets/footer.dart';
import 'gallery_item.dart';

void _nothing() {}

/// Task 1.5: the footer and the parts of a call.
final callSections = [
  GallerySection('Footer', [
    _footer(
      'footer chats, new alert',
      EdrakTab.chats,
      alert: true,
      approved: '02_chats',
    ),
    _footer(
      'footer calls, new alert',
      EdrakTab.calls,
      alert: true,
      approved: '02c_calls',
    ),
    _footer('footer shield', EdrakTab.shield, approved: '07_shield'),
    _footer('footer chats', EdrakTab.chats),
  ]),
  GallerySection('Call dock', [
    _dock('dock', approved: '04_call'),
    _dock('dock warned', warned: true, approved: '05_call_warning'),
    _dock('dock speaker on', speaker: true),
    _dock('dock muted', muted: true),
  ]),
  GallerySection('Call circles', [
    _circles('circles calm', 373, approved: '04_call'),
    _circles('circles warned', 453, warned: true, approved: '05_call_warning'),
    _circles('circles calm, saved', 373, saved: true),
    _circles('circles warned, saved', 453, warned: true, saved: true),
    GalleryItem('circles, tap to change', (_) => const _Change()),
  ]),
];

GalleryItem _footer(
  String name,
  EdrakTab tab, {
  bool alert = false,
  String? approved,
}) => GalleryItem(
  name,
  (_) => _Footer(tab, alert: alert),
  approved: approved == null ? null : Approved(approved, 0, 744, 390, 100),
);

class _Footer extends StatefulWidget {
  const _Footer(this.tab, {required this.alert});

  final EdrakTab tab;
  final bool alert;

  @override
  State<_Footer> createState() => _FooterState();
}

class _FooterState extends State<_Footer> {
  late EdrakTab _tab = widget.tab;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: EdrakColours.bgChats,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
      child: EdrakFooter(
        tab: _tab,
        newAlert: widget.alert,
        onTab: (tab) => setState(() => _tab = tab),
        onNewChat: _nothing,
        onNewCall: _nothing,
      ),
    ),
  );
}

GalleryItem _dock(
  String name, {
  bool warned = false,
  bool speaker = false,
  bool muted = false,
  String? approved,
}) => GalleryItem(
  name,
  (_) => ColoredBox(
    color: EdrakColours.bgCall,
    child: EdrakCallDock(
      warned: warned,
      speaker: speaker,
      muted: muted,
      onSpeaker: _nothing,
      onMute: _nothing,
      onEnd: _nothing,
    ),
  ),
  width: 358,
  approved: approved == null ? null : Approved(approved, 16, 730, 358, 86),
);

GalleryItem _circles(
  String name,
  double centre, {
  bool warned = false,
  bool saved = false,
  String? approved,
}) => GalleryItem(
  name,
  (_) => _Page(
    centre: centre,
    child: EdrakCallCircles('Horizon Bank', saved: saved, warned: warned),
  ),
  approved: approved == null ? null : Approved(approved, 0, 0, 390, 844),
);

/// A phone page with the middle of [child] at the height [centre].
class _Page extends StatelessWidget {
  const _Page({required this.centre, required this.child});

  final double centre;
  final Widget child;

  @override
  Widget build(BuildContext context) => ClipRect(
    child: ColoredBox(
      color: EdrakColours.bgCall,
      child: SizedBox(
        height: 844,
        child: Stack(
          alignment: Alignment.topCenter,
          children: [
            Positioned(
              top: centre - 150,
              height: 300,
              child: Center(child: child),
            ),
          ],
        ),
      ),
    ),
  );
}

/// For a real phone: how the calm light turns into the glow.
class _Change extends StatefulWidget {
  const _Change();

  @override
  State<_Change> createState() => _ChangeState();
}

class _ChangeState extends State<_Change> {
  bool _warned = false;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: () => setState(() => _warned = !_warned),
    child: _Page(
      centre: 422,
      child: EdrakCallCircles('Mariam Adel', saved: true, warned: _warned),
    ),
  );
}
