import 'package:material_ui/material_ui.dart';

import 'package:edrak/design/tokens.dart';
import 'package:edrak/design/typography.dart';
import 'package:edrak/design/widgets/pill_button.dart';

/// Stands in for a page that a later task of `docs/PLAN.md` builds. Its text is for the team, so it is not in
/// `docs/COPY.md`. No page of it may be left at the end of phase 2.
class LaterScreen extends StatelessWidget {
  const LaterScreen(this.what, {required this.task, super.key});

  final String what;
  final String task;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(EdrakSpace.screenSide),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(what, style: EdrakType.titleScreen600),
            const SizedBox(height: EdrakSpace.s8),
            Text(
              'For the team: this page comes with task $task.',
              style: EdrakType.body400.copyWith(color: EdrakColours.ink2),
            ),
            const Spacer(),
            EdrakPillButton(
              'Back',
              onTap: () => Navigator.of(context).maybePop(),
            ),
          ],
        ),
      ),
    ),
  );
}
