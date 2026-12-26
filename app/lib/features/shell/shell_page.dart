import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:edrak/data/local/store.dart';
import 'package:edrak/design/tokens.dart';
import 'package:edrak/design/typography.dart';
import 'package:edrak/design/widgets/avatar.dart';
import 'package:edrak/design/widgets/press.dart';
import 'package:edrak/features/shell/shell_screen.dart';
import 'package:edrak/router.dart';
import 'package:edrak/texts.dart';

/// One of the three pages: its title, my picture, and what the page shows. All of it scrolls together, so that a small
/// phone with large text still shows the list.
class ShellPage extends ConsumerWidget {
  const ShellPage({required this.title, required this.slivers, super.key});

  final String title;
  final List<Widget> slivers;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = ref.watch(storeProvider.select((data) => data.me));
    final top = MediaQuery.viewPaddingOf(context).top;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return CustomScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            EdrakSpace.screenSide,
            max(56, top + EdrakSpace.s8),
            EdrakSpace.screenSide,
            0,
          ),
          sliver: SliverToBoxAdapter(
            child: Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(title, style: EdrakType.titleScreen600),
                  ),
                ),
                EdrakPress(
                  onTap: () => context.push(Routes.me),
                  label: Texts.yourProfile,
                  child: EdrakAvatar(name?.displayName ?? '', me: true),
                ),
              ],
            ),
          ),
        ),
        ...slivers,
        SliverToBoxAdapter(
          child: SizedBox(height: max(ShellFrame.covered(context), keyboard)),
        ),
      ],
    );
  }
}
