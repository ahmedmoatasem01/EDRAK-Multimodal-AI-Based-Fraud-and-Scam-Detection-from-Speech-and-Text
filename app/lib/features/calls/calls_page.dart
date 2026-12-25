import 'package:flutter/widgets.dart';

import 'package:edrak/features/shell/shell_page.dart';
import 'package:edrak/texts.dart';

class CallsPage extends StatelessWidget {
  const CallsPage({super.key});

  @override
  Widget build(BuildContext context) =>
      const ShellPage(title: Texts.calls, slivers: []);
}
