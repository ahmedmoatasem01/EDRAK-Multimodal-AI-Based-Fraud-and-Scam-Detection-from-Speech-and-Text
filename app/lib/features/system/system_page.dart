import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import 'package:edrak/data/models/values.dart';
import 'package:edrak/design/tokens.dart';
import 'package:edrak/design/typography.dart';
import 'package:edrak/design/widgets/pill_button.dart';
import 'package:edrak/features/shell/form_page.dart';
import 'package:edrak/router.dart';
import 'package:edrak/texts.dart';

/// Why this phone is signed out. Its chats are gone already.
class SignedOutPage extends StatelessWidget {
  const SignedOutPage(this.why, {super.key});

  final SignedOutWhy why;

  @override
  Widget build(BuildContext context) => FormPage(
    title: switch (why) {
      SignedOutWhy.otherPhone => Texts.otherPhone,
      SignedOutWhy.suspended => Texts.suspended,
      SignedOutWhy.deleted => Texts.yourAccountDeleted,
      SignedOutWhy.expired => Texts.signInAgain,
    },
    buttons: [
      EdrakPillButton(Texts.ok, onTap: () => context.go(Routes.welcome)),
    ],
    children: [
      // A scammer who got the code signs in like this.
      if (why == SignedOutWhy.otherPhone)
        Text(
          Texts.otherPhoneNotYou,
          style: EdrakType.body400.copyWith(color: EdrakColours.ink2),
        ),
    ],
  );
}

/// The server no longer takes this version. The button to the store comes with the first address there (task 3.7).
class UpdatePage extends StatelessWidget {
  const UpdatePage({super.key});

  @override
  Widget build(BuildContext context) =>
      const FormPage(title: Texts.updateNeeded, buttons: [], children: []);
}
