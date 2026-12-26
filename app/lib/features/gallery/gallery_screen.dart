import 'package:material_ui/material_ui.dart';

import '../../design/tokens.dart';
import '../../design/typography.dart';
import 'gallery_item.dart';
import 'items_base.dart';
import 'items_basic.dart';
import 'items_call.dart';
import 'items_chat.dart';

final gallerySections = <GallerySection>[
  ...baseSections,
  ...basicSections,
  ...chatSections,
  ...callSections,
];

/// Every part of the look in every state. Only in the dev build.
class GalleryScreen extends StatelessWidget {
  const GalleryScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.symmetric(vertical: EdrakSpace.s20),
        children: [
          for (final section in gallerySections) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(
                EdrakSpace.screenSide,
                EdrakSpace.s20,
                EdrakSpace.screenSide,
                EdrakSpace.s8,
              ),
              child: Text(section.name, style: EdrakType.titleSection600),
            ),
            Wrap(
              spacing: EdrakSpace.s8,
              runSpacing: EdrakSpace.s12,
              children: [for (final item in section.items) GalleryTile(item)],
            ),
          ],
        ],
      ),
    ),
  );
}

class GalleryTile extends StatelessWidget {
  const GalleryTile(this.item, {super.key});

  final GalleryItem item;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: item.width < 100 ? 100 : item.width,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: EdrakSpace.listSide,
            vertical: EdrakSpace.s4,
          ),
          child: Text(
            item.name,
            style: EdrakType.labelSmall400.copyWith(color: EdrakColours.ink3),
          ),
        ),
        SizedBox(width: item.width, child: item.builder(context)),
      ],
    ),
  );
}
