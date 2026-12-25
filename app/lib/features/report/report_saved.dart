import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import 'package:edrak/design/typography.dart';
import 'package:edrak/design/widgets/pill_button.dart';
import 'package:edrak/features/shell/form_page.dart';
import 'package:edrak/texts.dart';

/// The server has saved the report. The page answers `true`, so that a page before it can close too.
class ReportSaved extends StatelessWidget {
  const ReportSaved(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) => FormPage(
    title: title,
    buttons: [EdrakPillButton(Texts.ok, onTap: () => context.pop(true))],
    children: [
      Semantics(
        liveRegion: true,
        child: const Text(Texts.thanksSaved, style: EdrakType.body400),
      ),
    ],
  );
}
