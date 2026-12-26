import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import 'package:edrak/features/join/privacy_text.dart';
import 'package:edrak/features/shell/form_page.dart';
import 'package:edrak/texts.dart';

/// The text the person agreed to.
class PrivacyPage extends StatelessWidget {
  const PrivacyPage({super.key});

  @override
  Widget build(BuildContext context) => FormPage(
    title: Texts.privacyTitle,
    onBack: () => context.pop(),
    buttons: const [],
    children: const [PrivacyText()],
  );
}
