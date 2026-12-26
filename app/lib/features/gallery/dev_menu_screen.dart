import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:edrak/data/backend_provider.dart';
import 'package:edrak/data/fake/scripts.dart';
import 'package:edrak/data/local/store.dart';
import 'package:edrak/data/models/values.dart';
import 'package:edrak/design/tokens.dart';
import 'package:edrak/design/typography.dart';
import 'package:edrak/design/widgets/pill_button.dart';
import 'package:edrak/features/gallery/gallery_screen.dart';
import 'package:edrak/features/system/system_page.dart';
import 'package:edrak/router.dart';

/// Only in the dev build: the gallery, and the scripts of the fake back end. Its texts are for the team, so they are
/// not in `docs/COPY.md`.
class DevMenuScreen extends ConsumerWidget {
  const DevMenuScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void open(Widget screen) =>
        Navigator.of(context)
            .push(MaterialPageRoute<void>(builder: (_) => screen));

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(EdrakSpace.screenSide),
          children: [
            const Text('For the team', style: EdrakType.titleScreen600),
            const SizedBox(height: EdrakSpace.s20),
            EdrakPillButton(
              'Gallery',
              onTap: () => open(const GalleryScreen()),
            ),
            const SizedBox(height: EdrakSpace.s20),
            const Text('System pages', style: EdrakType.titleSection600),
            for (final (label, page) in [
              ('Update needed', const UpdatePage()),
              for (final why in SignedOutWhy.values)
                ('Signed out: ${why.name}', SignedOutPage(why)),
            ]) ...[
              const SizedBox(height: EdrakSpace.s8),
              EdrakPillButton(
                label,
                kind: EdrakPillKind.secondary,
                onTap: () => open(page),
              ),
            ],
            const SizedBox(height: EdrakSpace.s20),
            const Text('Play a script', style: EdrakType.titleSection600),
            for (final script in Script.values) ...[
              const SizedBox(height: EdrakSpace.s8),
              EdrakPillButton(
                script.label,
                kind: EdrakPillKind.secondary,
                onTap: () {
                  ref.read(accountHereProvider.notifier).change(here: true);
                  ref.read(scriptProvider.notifier).play(script);
                  ref.invalidate(
                    backendProvider,
                  ); // the same script again starts at its beginning
                  context.go(Routes.chats);
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}
