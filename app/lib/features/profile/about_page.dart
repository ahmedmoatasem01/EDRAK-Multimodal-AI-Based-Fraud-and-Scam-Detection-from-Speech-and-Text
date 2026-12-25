import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'package:edrak/design/tokens.dart';
import 'package:edrak/design/typography.dart';
import 'package:edrak/features/profile/menu_row.dart';
import 'package:edrak/features/shell/edges.dart';
import 'package:edrak/features/shell/form_page.dart';
import 'package:edrak/router.dart';
import 'package:edrak/texts.dart';

final versionProvider = FutureProvider<String>(
  (_) async => (await PackageInfo.fromPlatform()).version,
  retry: (_, _) => null,
);

class AboutPage extends ConsumerWidget {
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => FormPage(
    title: Texts.about,
    onBack: () => context.pop(),
    buttons: const [],
    children: [
      Text(
        Texts.version(ref.watch(versionProvider).value ?? '').trim(),
        style: EdrakType.body400.copyWith(color: EdrakColours.ink2),
      ),
      const SizedBox(height: EdrakSpace.s12),
      MenuRow(
        Texts.licences,
        onTap: () => context.push(Routes.licences).ignore(),
      ),
    ],
  );
}

/// The licences of the font and of the packages, as they were written by their owners.
class LicencesPage extends StatefulWidget {
  const LicencesPage({super.key});

  @override
  State<LicencesPage> createState() => _LicencesPageState();
}

class _LicencesPageState extends State<LicencesPage> {
  final _all = <(String, String)>[];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await for (final entry in LicenseRegistry.licenses) {
      if (!mounted) return;
      _all.add((
        entry.packages.join(', '),
        entry.paragraphs.map((part) => part.text).join('\n\n'),
      ));
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: EdrakColours.ground,
    body: ListView.builder(
      padding: EdgeInsets.fromLTRB(
        EdrakSpace.screenSide,
        topEdge(context) + 1,
        EdrakSpace.screenSide,
        bottomEdge(context, 28),
      ),
      itemCount: _all.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) {
          return PageHead(Texts.licences, onBack: () => context.pop());
        }
        final (packages, text) = _all[index - 1];
        return Padding(
          padding: const EdgeInsets.only(top: EdrakSpace.s20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(packages, style: EdrakType.body600),
              const SizedBox(height: EdrakSpace.s6),
              Text(
                text,
                style: EdrakType.note400.copyWith(color: EdrakColours.ink2),
              ),
            ],
          ),
        );
      },
    ),
  );
}
