import 'package:flutter/widgets.dart';

import '../../design/icons.dart';
import '../../design/logo.dart';
import '../../design/tokens.dart';
import '../../design/wallpaper.dart';
import 'gallery_item.dart';

/// Task 1.2: logo, wallpaper and icons.
final baseSections = [
  GallerySection('Logo', [
    GalleryItem(
      'logo',
      (_) => const Padding(
        padding: EdgeInsets.all(EdrakSpace.s20),
        child: EdrakLogo(),
      ),
      width: 136,
      approved: const Approved('01_welcome', 8, 90, 136, 136),
    ),
  ]),
  GallerySection('Wallpaper', [
    GalleryItem(
      'wallpaper',
      (_) => const SizedBox(height: 260, child: EdrakWallpaper()),
      approved: const Approved('03c_chat_blocked', 0, 100, 390, 260),
    ),
  ]),
  GallerySection('Icons', [
    _icon(EdrakIcons.mark, 22, '03_chat_warning', 51, 657, _orange, _black),
    _icon(EdrakIcons.search, 20, '02_chats', 47, 144, _ink3, _field),
    _icon(EdrakIcons.microphone, 20, '03_chat_warning', 354, 798, _black, _ink),
    _icon(EdrakIcons.chat, 22, '02_chats', 52, 789, _black, _ink),
    _icon(EdrakIcons.phone, 22, '03_chat_warning', 314, 74, _ink, _chat),
    _icon(EdrakIcons.shield, 22, '07_shield', 160, 789, _black, _ink),
    _icon(EdrakIcons.pencil, 22, '02_chats', 340, 790, _ink, _field),
    _icon(EdrakIcons.keypad, 22, '02c_calls', 340, 790, _ink, _field),
    _icon(EdrakIcons.endCall, 26, '04_call', 331, 773, _ink, EdrakColours.end),
    _icon(EdrakIcons.speaker, 24, '04_call', 59, 773, _ink, _dock),
    _icon(EdrakIcons.microphoneOff, 24, null, 0, 0, _black, _ink),
    _icon(EdrakIcons.callIn, 15, '02c_calls', 90, 271, _warnText, _black),
    _icon(EdrakIcons.callOut, 15, '02c_calls', 90, 343, _ink2, _black),
    _icon(EdrakIcons.callMissed, 15, '02c_calls', 90, 415, _ink, _black),
    _icon(EdrakIcons.back, 24, '03_chat_warning', 26, 74, _ink, _chat),
    _icon(EdrakIcons.down, 24, '04_call', 36, 72, _ink, EdrakColours.bgCall),
    _icon(EdrakIcons.more, 22, '03_chat_warning', 362, 74, _ink, _chat),
    _icon(EdrakIcons.close, 22, '06_help_now', 32, 72, _ink, _help),
    _icon(EdrakIcons.read, 16, '03_chat_warning', 358, 446, _black, _ink),
    _icon(EdrakIcons.sent, 16, null, 0, 0, _black, _ink),
    _icon(EdrakIcons.tick, 17, '06b_help_now_step_done', 49, 368, _help, _ink),
    _icon(EdrakIcons.play, 16, '03_chat_warning', 40, 496, _ink, _soft),
    _icon(EdrakIcons.pause, 16, null, 0, 0, _ink, _soft),
    _icon(EdrakIcons.send, 20, '03b_chat_hold_to_send', 355, 798, _black, _ink),
    _icon(EdrakIcons.flag, 18, '07_shield', 139, 596, _ink, _black),
    GalleryItem(
      'verified',
      (_) => const SizedBox.square(
        dimension: 40,
        child: Center(child: EdrakSeal()),
      ),
      width: 40,
      approved: const Approved('02_chats', 181, 515, 40, 40),
    ),
  ]),
];

const _ink = EdrakColours.ink;
const _ink2 = EdrakColours.ink2;
const _ink3 = EdrakColours.ink3;
const _black = EdrakColours.ground;
const _field = EdrakColours.field;
const _soft = EdrakColours.btnSoft;
const _chat = EdrakColours.bgChat;
const _orange = EdrakColours.warn;
const _warnText = EdrakColours.warnText;
const _help = EdrakColours.bgHelp;
const _dock = EdrakColours.av1;

/// [x] and [y] are the middle of the icon in the approved picture.
GalleryItem _icon(
  EdrakIcons icon,
  double size,
  String? screen,
  double x,
  double y,
  Color colour,
  Color ground,
) => GalleryItem(
  'icon ${icon.name}',
  (_) => ColoredBox(
    color: ground,
    child: SizedBox.square(
      dimension: 32,
      child: Center(
        child: EdrakIcon(icon, size: size, color: colour),
      ),
    ),
  ),
  width: 32,
  approved: screen == null ? null : Approved(screen, x - 16, y - 16, 32, 32),
);
