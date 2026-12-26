import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:edrak/design/icons.dart';
import 'package:edrak/design/tokens.dart';
import 'package:edrak/design/typography.dart';
import 'package:edrak/design/widgets/pill_button.dart';
import 'package:edrak/features/shell/form_page.dart';
import 'package:edrak/features/onboarding/phone_makers.dart';
import 'package:edrak/platform/phone_access.dart';
import 'package:edrak/router.dart';
import 'package:edrak/texts.dart';

/// What the phone must allow, one row each, and a ring to try it. Opened once after joining, and from "My profile".
class PermissionsPage extends ConsumerStatefulWidget {
  const PermissionsPage({super.key});

  @override
  ConsumerState<PermissionsPage> createState() => _PermissionsPageState();
}

class _PermissionsPageState extends ConsumerState<PermissionsPage> {
  static const _ringTime = Duration(seconds: 10);

  late final PhoneAccess _phone = ref.read(phoneAccessProvider);
  late final AppLifecycleListener _life;
  final _states = <Access, AccessState?>{};
  PhoneMaker? _maker;
  Timer? _ringing;
  bool _asking = false;
  String? _note;

  @override
  void initState() {
    super.initState();
    // The person may come back from the settings.
    _life = AppLifecycleListener(onResume: () => unawaited(_look()));
    unawaited(_look());
    unawaited(_findMaker());
  }

  @override
  void dispose() {
    _life.dispose();
    if (_ringing != null) {
      _ringing!.cancel();
      unawaited(_phone.stopRing());
    }
    super.dispose();
  }

  Future<void> _look() async {
    for (final access in Access.values) {
      final now = await _phone.state(access);
      if (!mounted) return;
      setState(() {
        // The phone does not remember after a "no" that the question was asked, this page does.
        final stillNo =
            now == AccessState.ask && _states[access] == AccessState.refused;
        if (!stillNo) _states[access] = now;
      });
    }
  }

  Future<void> _findMaker() async {
    final maker = PhoneMaker.of(await _phone.maker());
    if (mounted) setState(() => _maker = maker);
  }

  Future<void> _ask(Access access) async {
    if (_asking) return;
    _asking = true;
    try {
      final answer = await _phone.ask(access);
      if (mounted) setState(() => _states[access] = answer);
    } finally {
      _asking = false;
    }
  }

  Future<void> _ring() async {
    if (_ringing != null) {
      _stopRing();
      await _phone.stopRing();
      return;
    }
    final rings = await _phone.ring(_ringTime);
    if (!mounted) return;
    setState(() {
      _note = rings ? Texts.rings : Texts.noRing;
      if (rings) _ringing = Timer(_ringTime, _stopRing);
    });
  }

  void _stopRing() {
    _ringing?.cancel();
    setState(() => _ringing = _note = null);
  }

  void _leave() => context.canPop() ? context.pop() : context.go(Routes.chats);

  @override
  Widget build(BuildContext context) {
    final maker = _maker;
    return FormPage(
      title: Texts.letRing,
      note: _note,
      onBack: Navigator.of(context).canPop() ? _leave : null,
      buttons: [
        EdrakPillButton(Texts.continueOn, height: 54, onTap: _leave),
        EdrakPillButton(
          _ringing == null ? Texts.testRing : Texts.stop,
          height: 54,
          kind: EdrakPillKind.secondary,
          onTap: _states[Access.notifications] == AccessState.on ? _ring : null,
        ),
      ],
      children: [
        for (final access in Access.values)
          if (_states[access] case final state?)
            _Row(
              access,
              state: state,
              onAsk: () => _ask(access),
              onSettings: () => _phone.openSettings(access),
            ),
        if (maker != null) ...[
          const SizedBox(height: EdrakSpace.s20),
          Text(Texts.makerStops(maker.name), style: EdrakType.body600),
          const SizedBox(height: EdrakSpace.s6),
          Text(
            maker.help,
            style: EdrakType.body400.copyWith(color: EdrakColours.ink2),
          ),
          const SizedBox(height: EdrakSpace.s12),
          EdrakPillButton(
            Texts.openSettings,
            small: true,
            kind: EdrakPillKind.secondary,
            onTap: _phone.openSettings,
          ),
        ],
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(
    this.access, {
    required this.state,
    required this.onAsk,
    required this.onSettings,
  });

  final Access access;
  final AccessState state;
  final VoidCallback onAsk;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) {
    final (icon, why, without) = switch (access) {
      Access.notifications => (
        EdrakIcons.speaker,
        Texts.notificationsWhy,
        Texts.noNotifications,
      ),
      Access.microphone => (
        EdrakIcons.microphone,
        Texts.microphoneWhy,
        Texts.noMicrophone,
      ),
      Access.fullScreen => (
        EdrakIcons.phone,
        Texts.fullScreenWhy,
        Texts.noFullScreen,
      ),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: EdrakSpace.s10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: EdrakIcon(icon, size: 20, color: EdrakColours.ink2),
          ),
          const SizedBox(width: EdrakSpace.s12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(why, style: EdrakType.body400),
                if (state == AccessState.refused) ...[
                  const SizedBox(height: EdrakSpace.s4),
                  Text(
                    without,
                    style: EdrakType.note400.copyWith(
                      color: EdrakColours.cautionText,
                    ),
                  ),
                ],
                if (state != AccessState.on) ...[
                  const SizedBox(height: EdrakSpace.s10),
                  EdrakPillButton(
                    state == AccessState.ask ? Texts.allow : Texts.settings,
                    small: true,
                    // The one white button of the page is "Continue".
                    kind: EdrakPillKind.secondary,
                    onTap: state == AccessState.ask ? onAsk : onSettings,
                  ),
                ],
              ],
            ),
          ),
          if (state == AccessState.on) ...[
            const SizedBox(width: EdrakSpace.s12),
            Text(
              Texts.on,
              style: EdrakType.body400.copyWith(color: EdrakColours.ink2),
            ),
          ],
        ],
      ),
    );
  }
}
