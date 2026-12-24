import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// The text styles of `design/ui_handoff/tokens.json`. The number at the end of
/// a name is the weight. The letter spacing is always written, because Material
/// would add its own. The colour is chosen where the style is used.
abstract final class EdrakType {
  static const family = 'Readex Pro';

  /// Times, footer labels, small notes.
  static const labelSmall400 = TextStyle(
    fontFamily: family,
    fontSize: 12,
    height: 16 / 12,
    fontWeight: FontWeight.w400,
    leadingDistribution: TextLeadingDistribution.even,
    letterSpacing: 0,
  );
  static const labelSmall500 = TextStyle(
    fontFamily: family,
    fontSize: 12,
    height: 16 / 12,
    fontWeight: FontWeight.w500,
    leadingDistribution: TextLeadingDistribution.even,
    letterSpacing: 0,
  );

  /// Chips, day chip.
  static const label400 = TextStyle(
    fontFamily: family,
    fontSize: 13,
    height: 18 / 13,
    fontWeight: FontWeight.w400,
    leadingDistribution: TextLeadingDistribution.even,
    letterSpacing: 0,
  );
  static const label500 = TextStyle(
    fontFamily: family,
    fontSize: 13,
    height: 18 / 13,
    fontWeight: FontWeight.w500,
    leadingDistribution: TextLeadingDistribution.even,
    letterSpacing: 0,
  );

  /// Second lines, pills.
  static const note400 = TextStyle(
    fontFamily: family,
    fontSize: 14,
    height: 20 / 14,
    fontWeight: FontWeight.w400,
    leadingDistribution: TextLeadingDistribution.even,
    letterSpacing: 0,
  );
  static const note500 = TextStyle(
    fontFamily: family,
    fontSize: 14,
    height: 20 / 14,
    fontWeight: FontWeight.w500,
    leadingDistribution: TextLeadingDistribution.even,
    letterSpacing: 0,
  );

  /// Small buttons.
  static const buttonSmall500 = TextStyle(
    fontFamily: family,
    fontSize: 15,
    height: 20 / 15,
    fontWeight: FontWeight.w500,
    leadingDistribution: TextLeadingDistribution.even,
    letterSpacing: 0,
  );
  static const buttonSmall600 = TextStyle(
    fontFamily: family,
    fontSize: 15,
    height: 20 / 15,
    fontWeight: FontWeight.w600,
    leadingDistribution: TextLeadingDistribution.even,
    letterSpacing: 0,
  );

  /// Messages, rows, buttons.
  static const body400 = TextStyle(
    fontFamily: family,
    fontSize: 16,
    height: 22 / 16,
    fontWeight: FontWeight.w400,
    leadingDistribution: TextLeadingDistribution.even,
    letterSpacing: 0,
  );
  static const body500 = TextStyle(
    fontFamily: family,
    fontSize: 16,
    height: 22 / 16,
    fontWeight: FontWeight.w500,
    leadingDistribution: TextLeadingDistribution.even,
    letterSpacing: 0,
  );
  static const body600 = TextStyle(
    fontFamily: family,
    fontSize: 16,
    height: 22 / 16,
    fontWeight: FontWeight.w600,
    leadingDistribution: TextLeadingDistribution.even,
    letterSpacing: 0,
  );

  /// Longer lines.
  static const bodyLoose400 = TextStyle(
    fontFamily: family,
    fontSize: 16,
    height: 24 / 16,
    fontWeight: FontWeight.w400,
    leadingDistribution: TextLeadingDistribution.even,
    letterSpacing: 0,
  );

  /// The line under a warning title in a call.
  static const cardLine400 = TextStyle(
    fontFamily: family,
    fontSize: 18,
    height: 26 / 18,
    fontWeight: FontWeight.w400,
    leadingDistribution: TextLeadingDistribution.even,
    letterSpacing: 0,
  );
  static const cardLine500 = TextStyle(
    fontFamily: family,
    fontSize: 18,
    height: 26 / 18,
    fontWeight: FontWeight.w500,
    leadingDistribution: TextLeadingDistribution.even,
    letterSpacing: 0,
  );

  /// Warning card title.
  static const titleCard600 = TextStyle(
    fontFamily: family,
    fontSize: 20,
    height: 25 / 20,
    fontWeight: FontWeight.w600,
    leadingDistribution: TextLeadingDistribution.even,
    letterSpacing: 0,
  );

  /// Names in a call, section titles.
  static const titleSection600 = TextStyle(
    fontFamily: family,
    fontSize: 22,
    height: 28 / 22,
    fontWeight: FontWeight.w600,
    leadingDistribution: TextLeadingDistribution.even,
    letterSpacing: 0,
  );

  /// Arabic name on Welcome.
  static const wordmarkAr500 = TextStyle(
    fontFamily: family,
    fontSize: 24,
    height: 34 / 24,
    fontWeight: FontWeight.w500,
    leadingDistribution: TextLeadingDistribution.even,
    letterSpacing: 0,
  );

  /// Screen titles.
  static const titleScreen600 = TextStyle(
    fontFamily: family,
    fontSize: 28,
    height: 34 / 28,
    fontWeight: FontWeight.w600,
    leadingDistribution: TextLeadingDistribution.even,
    letterSpacing: -0.01 * 28,
  );

  /// Help now, call warning title.
  static const titleBig600 = TextStyle(
    fontFamily: family,
    fontSize: 34,
    height: 40 / 34,
    fontWeight: FontWeight.w600,
    leadingDistribution: TextLeadingDistribution.even,
    letterSpacing: -0.01 * 34,
  );

  /// EDRAK on Welcome.
  static const wordmark600 = TextStyle(
    fontFamily: family,
    fontSize: 40,
    height: 44 / 40,
    fontWeight: FontWeight.w600,
    leadingDistribution: TextLeadingDistribution.even,
    letterSpacing: 0.14 * 40,
  );
}

/// The licence of the font must be readable in the app.
void registerFontLicence() {
  LicenseRegistry.addLicense(() async* {
    final text = await rootBundle.loadString('assets/fonts/OFL.txt');
    yield LicenseEntryWithLineBreaks(const [EdrakType.family], text);
  });
}
