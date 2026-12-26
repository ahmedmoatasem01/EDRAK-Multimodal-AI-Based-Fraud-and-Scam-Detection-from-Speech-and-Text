import 'package:material_ui/material_ui.dart';

import '../motion.dart';
import '../tokens.dart';
import '../typography.dart';

/// A page that comes up from the bottom. No approved picture shows one: it uses
/// the ground of the fields and the corner size `sheet` of the design.
class EdrakSheet extends StatelessWidget {
  const EdrakSheet({required this.children, this.title, super.key});

  final String? title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final title = this.title;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(
        EdrakSpace.screenSide,
        EdrakSpace.s12,
        EdrakSpace.screenSide,
        EdrakSpace.s20,
      ),
      decoration: const BoxDecoration(
        color: EdrakColours.field,
        border: Border(top: BorderSide(color: EdrakColours.fieldLine)),
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(EdrakRadius.sheet),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: EdrakColours.ink3,
                  borderRadius: BorderRadius.circular(EdrakRadius.pill),
                ),
              ),
            ),
            const SizedBox(height: EdrakSpace.s16),
            if (title != null) ...[
              Semantics(
                header: true,
                child: Text(
                  title,
                  style: EdrakType.titleCard600.copyWith(
                    color: EdrakColours.ink,
                  ),
                ),
              ),
              const SizedBox(height: EdrakSpace.s12),
            ],
            ...children,
          ],
        ),
      ),
    );
  }
}

Future<T?> showEdrakSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
}) {
  final motion = EdrakMotions.cardIn.of(context);
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    // With large text a sheet can want the whole screen. A part of the page always stays free: a tap there closes it.
    constraints: BoxConstraints(
      maxHeight:
          MediaQuery.sizeOf(context).height -
          MediaQuery.viewPaddingOf(context).top -
          EdrakTouch.minTarget,
    ),
    backgroundColor: EdrakColours.fade0,
    barrierColor: EdrakShadows.glass.color,
    sheetAnimationStyle: AnimationStyle(
      duration: motion.duration,
      curve: motion.curve,
      reverseDuration: EdrakMotions.fade.of(context).duration,
    ),
    builder: (context) => SingleChildScrollView(child: builder(context)),
  );
}
