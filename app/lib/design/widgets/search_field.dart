import 'package:material_ui/material_ui.dart';

import '../../texts.dart';
import '../icons.dart';
import '../tokens.dart';
import '../typography.dart';

class EdrakSearchField extends StatelessWidget {
  const EdrakSearchField({
    this.controller,
    this.onChanged,
    this.focusNode,
    super.key,
  });

  final TextEditingController? controller;
  final ValueChanged<String>? onChanged;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) => EdrakFieldBox(
    child: Row(
      children: [
        const EdrakIcon(EdrakIcons.search, size: 20, color: EdrakColours.ink3),
        const SizedBox(width: EdrakSpace.s10),
        Expanded(
          child: EdrakTextInput(
            hint: Texts.search,
            style: EdrakType.buttonSmall500.copyWith(
              fontWeight: FontWeight.w400,
            ),
            controller: controller,
            focusNode: focusNode,
            onChanged: onChanged,
            action: TextInputAction.search,
          ),
        ),
      ],
    ),
  );
}

/// The dark pill around a text input.
class EdrakFieldBox extends StatelessWidget {
  const EdrakFieldBox({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: EdrakTouch.minTarget),
    padding: const EdgeInsets.symmetric(horizontal: EdrakSpace.s16),
    decoration: BoxDecoration(
      color: EdrakColours.field,
      border: Border.all(color: EdrakColours.fieldLine),
      // Not 999: with many lines the ends would become a half circle.
      borderRadius: BorderRadius.circular(EdrakRadius.tile),
    ),
    child: child,
  );
}

/// A Material text input without any of its own look.
class EdrakTextInput extends StatelessWidget {
  const EdrakTextInput({
    required this.hint,
    required this.style,
    this.controller,
    this.focusNode,
    this.onChanged,
    this.action,
    this.maxLines = 1,
    super.key,
  });

  final String hint;
  final TextStyle style;
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final ValueChanged<String>? onChanged;
  final TextInputAction? action;
  final int maxLines;

  @override
  Widget build(BuildContext context) => Material(
    type: MaterialType.transparency,
    child: TextField(
      controller: controller,
      focusNode: focusNode,
      onChanged: onChanged,
      textInputAction: action,
      minLines: 1,
      maxLines: maxLines,
      style: style.copyWith(color: EdrakColours.ink),
      cursorWidth: 2,
      decoration: InputDecoration(
        isDense: true,
        border: InputBorder.none,
        contentPadding: const EdgeInsets.symmetric(vertical: 12),
        hintText: hint,
        hintStyle: style.copyWith(color: EdrakColours.ink3),
      ),
    ),
  );
}
