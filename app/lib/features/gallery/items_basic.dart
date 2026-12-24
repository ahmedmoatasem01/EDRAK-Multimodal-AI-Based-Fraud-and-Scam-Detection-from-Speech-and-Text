import 'package:flutter/widgets.dart';

import '../../design/icons.dart';
import '../../design/tokens.dart';
import '../../design/typography.dart';
import '../../design/widgets/avatar.dart';
import '../../design/widgets/empty_state.dart';
import '../../design/widgets/filter_chip.dart';
import '../../design/widgets/pill_button.dart';
import '../../design/widgets/search_field.dart';
import '../../design/widgets/sheet.dart';
import '../../design/widgets/snackbar.dart';
import '../../design/widgets/status_chip.dart';
import '../../design/widgets/step_row.dart';
import 'gallery_item.dart';

void _nothing() {}

/// Task 1.3: the basic components.
final basicSections = [
  GallerySection('Buttons', [
    GalleryItem(
      'button main',
      (_) => const EdrakPillButton(
        'Continue with Google',
        height: 54,
        onTap: _nothing,
      ),
      width: 334,
      approved: const Approved('01_welcome', 28, 688, 334, 54),
    ),
    GalleryItem(
      'button second',
      (_) => const EdrakPillButton(
        'Use email',
        height: 54,
        kind: EdrakPillKind.secondary,
        onTap: _nothing,
      ),
      width: 334,
      approved: const Approved('01_welcome', 28, 754, 334, 54),
    ),
    GalleryItem(
      'button with icon',
      (_) => const EdrakPillButton(
        'Report a scam',
        small: true,
        icon: EdrakIcons.flag,
        kind: EdrakPillKind.secondary,
        onTap: _nothing,
      ),
      width: 350,
      approved: const Approved('07_shield', 20, 572, 350, 48),
    ),
    GalleryItem(
      'button plain',
      (_) => const ColoredBox(
        color: EdrakColours.bgHelp,
        child: EdrakPillButton(
          'Report Horizon Bank',
          icon: EdrakIcons.flag,
          kind: EdrakPillKind.plain,
          onTap: _nothing,
        ),
      ),
      width: 350,
      approved: const Approved('06b_help_now_step_done', 20, 768, 350, 48),
    ),
    GalleryItem(
      'button warning first',
      (_) => const EdrakPillButton(
        'Block',
        kind: EdrakPillKind.warningFirst,
        onTap: _nothing,
      ),
      width: 162,
      approved: const Approved('03_chat_warning', 29, 695, 162, 48),
    ),
    GalleryItem(
      'button warning second',
      (_) => const EdrakPillButton(
        'I shared it',
        kind: EdrakPillKind.warningSecond,
        onTap: _nothing,
      ),
      width: 162,
      approved: const Approved('03_chat_warning', 199, 695, 162, 48),
    ),
    GalleryItem(
      'button off',
      (_) => const EdrakPillButton('Send code', height: 54, onTap: null),
      width: 334,
    ),
  ]),
  GallerySection('Avatars', [
    _avatar('avatar not saved, warned', '02_chats', 12, 226, (_) {
      return const EdrakAvatar('Horizon Bank', saved: false, warned: true);
    }),
    _avatar('avatar grey 2', '02_chats', 12, 298, (_) {
      return const EdrakAvatar('Mariam Adel', tone: 1);
    }),
    _avatar('avatar grey 4, one letter', '02_chats', 12, 370, (_) {
      return const EdrakAvatar('Mama', tone: 3);
    }),
    _avatar('avatar grey 3', '02_chats', 12, 442, (_) {
      return const EdrakAvatar('Youssef Samir', tone: 2);
    }),
    _avatar('avatar grey 5', '02_chats', 12, 514, (_) {
      return const EdrakAvatar('Horizon Bank', tone: 4);
    }),
    _avatar('avatar grey 1', '02_chats', 12, 586, (_) {
      return const EdrakAvatar('Sara Fathy');
    }),
    _avatar('avatar me', '02_chats', 314, 48, (_) {
      return const EdrakAvatar('Nour Hassan', me: true);
    }),
    _avatar('avatar in a chat', '03_chat_warning', 38, 42, (_) {
      return const EdrakAvatar('Horizon Bank', size: 40, saved: false);
    }),
    _avatar('avatar arabic', null, 0, 0, (_) => const EdrakAvatar('أحمد علي')),
    _avatar('avatar no name', null, 0, 0, (_) => const EdrakAvatar('')),
  ]),
  GallerySection('Filters', [
    GalleryItem(
      'filter chosen',
      (_) => const EdrakFilterChip('All', selected: true, onTap: _nothing),
      width: 180,
      approved: const Approved('02_chats', 20, 175, 48, 48),
    ),
    GalleryItem(
      'filter',
      (_) => const EdrakFilterChip('Unread', selected: false, onTap: _nothing),
      width: 180,
      approved: const Approved('02_chats', 72, 175, 78, 48),
    ),
    GalleryItem(
      'filter with dot',
      (_) => const EdrakFilterChip(
        'Flagged',
        selected: false,
        warning: true,
        onTap: _nothing,
      ),
      width: 180,
      approved: const Approved('02_chats', 154, 175, 96, 48),
    ),
    GalleryItem(
      'filter with dot, chosen',
      (_) => const EdrakFilterChip(
        'Flagged',
        selected: true,
        warning: true,
        onTap: _nothing,
      ),
      width: 180,
    ),
  ]),
  GallerySection('Search', [
    GalleryItem(
      'search empty',
      (_) => const EdrakSearchField(),
      width: 350,
      approved: const Approved('02_chats', 20, 120, 350, 48),
    ),
    GalleryItem('search with text', (_) => const _Filled(), width: 350),
  ]),
  GallerySection('Call status', [
    GalleryItem(
      'status protected',
      (_) => const _Left(EdrakStatusChip(EdrakCallStatus.protected)),
      width: 220,
      approved: const Approved('04_call', 244, 55, 130, 34),
    ),
    GalleryItem(
      'status flagged',
      (_) => const _Left(EdrakStatusChip(EdrakCallStatus.flagged)),
      width: 220,
      approved: const Approved('05_call_warning', 244, 55, 130, 34),
    ),
    GalleryItem(
      'status not checked',
      (_) => const _Left(EdrakStatusChip(EdrakCallStatus.notChecked)),
      width: 220,
    ),
  ]),
  GallerySection('Snackbar', [
    GalleryItem(
      'snackbar undo',
      (_) => const EdrakSnackbar(
        'Horizon Bank blocked',
        action: 'Undo',
        onAction: _nothing,
      ),
      width: 366,
      approved: const Approved('03c_chat_blocked', 12, 772, 366, 48),
    ),
    GalleryItem(
      'snackbar only text',
      (_) => const EdrakSnackbar('Thanks. Saved.'),
      width: 366,
    ),
  ]),
  GallerySection('Sheet', [
    GalleryItem(
      'sheet',
      (_) => EdrakSheet(
        title: 'horizon-bank.example',
        children: [
          Text(
            'New or hidden site',
            style: EdrakType.body400.copyWith(color: EdrakColours.cautionText),
          ),
          const SizedBox(height: EdrakSpace.s20),
          const Row(
            children: [
              Expanded(child: EdrakPillButton('Copy', onTap: _nothing)),
              SizedBox(width: EdrakSpace.s8),
              Expanded(
                child: EdrakPillButton(
                  'Open',
                  kind: EdrakPillKind.secondary,
                  onTap: _nothing,
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  ]),
  GallerySection('Help now rows', [
    _step('step now, with call', '06_help_now', 334, 1, EdrakStepState.current),
    _step('step done', '06b_help_now_step_done', 334, 1, EdrakStepState.done),
    _step('step now', '06b_help_now_step_done', 412, 2, EdrakStepState.current),
    _step('step later', '06b_help_now_step_done', 490, 3, EdrakStepState.todo),
  ]),
  GallerySection('Empty', [
    GalleryItem(
      'empty chats',
      (_) => const EdrakEmptyState(
        'No chats yet. Start one.',
        icon: EdrakIcons.chat,
      ),
    ),
    GalleryItem(
      'empty shield',
      (_) =>
          const EdrakEmptyState('No warnings. Good.', icon: EdrakIcons.shield),
    ),
  ]),
];

GalleryItem _avatar(
  String name,
  String? screen,
  double left,
  double top,
  WidgetBuilder builder,
) => GalleryItem(
  name,
  (context) =>
      SizedBox.square(dimension: 64, child: Center(child: builder(context))),
  width: 64,
  approved: screen == null ? null : Approved(screen, left, top, 64, 64),
);

GalleryItem _step(
  String name,
  String screen,
  double top,
  int number,
  EdrakStepState state,
) => GalleryItem(
  name,
  (_) => ColoredBox(
    color: EdrakColours.bgHelp,
    child: EdrakStepRow(
      const [
        'Call your bank',
        'Change your password',
        'Sign out other devices',
      ][number - 1],
      number: number,
      state: state,
      onMark: _nothing,
      onCall: number == 1 ? _nothing : null,
    ),
  ),
  width: 350,
  approved: Approved(screen, 20, top, 350, 68),
);

class _Left extends StatelessWidget {
  const _Left(this.child);

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      Align(alignment: Alignment.centerLeft, heightFactor: 1, child: child);
}

class _Filled extends StatefulWidget {
  const _Filled();

  @override
  State<_Filled> createState() => _FilledState();
}

class _FilledState extends State<_Filled> {
  final _text = TextEditingController(text: 'Mariam');

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => EdrakSearchField(controller: _text);
}
