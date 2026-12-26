import 'package:flutter/services.dart';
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
    this.maxLength,
    this.keyboard,
    this.autofill,
    this.onSubmitted,
    this.focused = false,
    this.digits = false,
    this.align = TextAlign.start,
    super.key,
  });

  final String hint;
  final TextStyle style;
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final ValueChanged<String>? onChanged;
  final TextInputAction? action;
  final int maxLines;

  /// Counted like the server does. What is longer is cut off.
  final int? maxLength;
  final TextInputType? keyboard;

  /// What the phone may fill in by itself, one of [AutofillHints].
  final String? autofill;
  final ValueChanged<String>? onSubmitted;

  /// Opens the keyboard at once.
  final bool focused;

  /// Takes only digits. Arabic ones become 0 to 9.
  final bool digits;
  final TextAlign align;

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
      inputFormatters: [
        if (digits) _Digits(),
        if (maxLength case final most?) _Cut(most),
      ],
      keyboardType: keyboard,
      autofillHints: autofill == null ? null : [autofill!],
      // Addresses and codes are not words.
      autocorrect: keyboard == null,
      enableSuggestions: keyboard == null,
      onSubmitted: onSubmitted,
      autofocus: focused,
      textAlign: align,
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

class _Digits extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue old,
    TextEditingValue now,
  ) {
    final text = String.fromCharCodes([
      for (final unit in now.text.runes)
        if (unit case >= 0x30 && <= 0x39)
          unit
        else if (unit case >= 0x660 && <= 0x669)
          unit - 0x660 + 0x30
        else if (unit case >= 0x6F0 && <= 0x6F9)
          unit - 0x6F0 + 0x30,
    ]);
    if (text == now.text) return now;
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}

class _Cut extends TextInputFormatter {
  _Cut(this.most);

  final int most;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue old,
    TextEditingValue now,
  ) {
    if (now.text.length <= most) return now;
    // Not through the middle of an emoji.
    final half = now.text.codeUnitAt(most - 1) & 0xFC00 == 0xD800;
    final text = now.text.substring(0, half ? most - 1 : most);
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}
