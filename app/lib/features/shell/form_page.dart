import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'package:edrak/design/icons.dart';
import 'package:edrak/design/tokens.dart';
import 'package:edrak/design/typography.dart';
import 'package:edrak/design/widgets/marked_text.dart';
import 'package:edrak/design/widgets/press.dart';
import 'package:edrak/design/widgets/snackbar.dart';
import 'package:edrak/features/shell/edges.dart';
import 'package:edrak/texts.dart';

/// A page that asks for one thing: the arrow, a title, what is asked, and the buttons at the bottom, above the keyboard.
class FormPage extends StatelessWidget {
  const FormPage({
    required this.title,
    required this.children,
    required this.buttons,
    this.note,
    this.onBack,
    this.seal = false,
    super.key,
  });

  final String title;
  final List<Widget> children;
  final List<Widget> buttons;

  /// What went wrong, or what just happened.
  final String? note;

  /// Null: there is no way back from here.
  final VoidCallback? onBack;

  /// The seal of a verified business behind the title.
  final bool seal;

  @override
  Widget build(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    return Scaffold(
      backgroundColor: EdrakColours.ground,
      body: LayoutBuilder(
        builder: (context, box) => SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: box.maxHeight),
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                EdrakSpace.screenSide,
                topEdge(context) + 1,
                EdrakSpace.screenSide,
                keyboard ? EdrakSpace.s12 : max(28, bottomEdge(context, 28)),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                // A short title stays at the side.
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      PageHead(title, onBack: onBack, seal: seal),
                      const SizedBox(height: EdrakSpace.s20),
                      ...children,
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: EdrakSpace.s20),
                    child: Column(
                      children: [
                        if (note != null) ...[
                          EdrakSnackbar(note!),
                          const SizedBox(height: EdrakSpace.s12),
                        ],
                        for (final (i, button) in buttons.indexed)
                          Padding(
                            padding: EdgeInsets.only(
                              top: i == 0 ? 0 : EdrakSpace.s12,
                            ),
                            child: button,
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The arrow, and under it the title.
class PageHead extends StatelessWidget {
  const PageHead(
    this.title, {
    required this.onBack,
    this.seal = false,
    super.key,
  });

  final String title;

  /// Null: there is no way back from here.
  final VoidCallback? onBack;
  final bool seal;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (onBack == null)
        const SizedBox(height: EdrakTouch.minTarget)
      else
        Transform.translate(
          offset: const Offset(-12, 0),
          child: EdrakPress(
            onTap: onBack,
            label: Texts.back,
            child: const EdrakIcon(
              EdrakIcons.back,
              size: 24,
              color: EdrakColours.ink,
            ),
          ),
        ),
      const SizedBox(height: EdrakSpace.s16),
      Semantics(
        header: true,
        child: seal
            ? Row(
                children: [
                  Flexible(child: _Title(title)),
                  const SizedBox(width: EdrakSpace.s8),
                  const EdrakSeal(size: 20),
                ],
              )
            : _Title(title),
      ),
    ],
  );
}

/// The title may be a name. A very long one must not push the page away.
class _Title extends StatelessWidget {
  const _Title(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    textDirection: directionOf(text),
    textAlign: TextAlign.left,
    maxLines: 3,
    overflow: TextOverflow.ellipsis,
    style: EdrakType.titleScreen600,
  );
}
