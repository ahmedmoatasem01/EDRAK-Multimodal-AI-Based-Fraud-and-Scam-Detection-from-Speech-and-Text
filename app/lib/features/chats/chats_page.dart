import 'package:flutter/widgets.dart';

import 'package:edrak/features/shell/shell_page.dart';
import 'package:edrak/texts.dart';

class ChatsPage extends StatelessWidget {
  const ChatsPage({super.key});

  @override
  Widget build(BuildContext context) =>
      const ShellPage(title: Texts.chats, slivers: []);
}
