import 'package:flutter/widgets.dart';

/// The approved values of `design/ui_handoff/tokens.json`, with the same names.
/// The look is approved: a value changes in that file first, never only here.
/// `test/unit/design/tokens_test.dart` compares both.
abstract final class EdrakColours {
  static const ground = Color(0xFF000000);
  static const ink = Color(0xFFFFFFFF);
  static const ink2 = Color(0xFFA3A3A3);
  static const ink3 = Color(0xFF8C8C8C);
  static const inkHi = Color(0xFFD4D4D4);
  static const focus = Color(0xFFFFFFFF);
  static const rowPress = Color.fromRGBO(255, 255, 255, 0.06);
  static const field = Color(0xFF141414);
  static const fieldLine = Color.fromRGBO(255, 255, 255, 0.07);
  static const btnSoft = Color(0xFF1C1C1C);
  static const chipInk = Color(0xFFB8B8B8);
  static const btn2 = Color.fromRGBO(255, 255, 255, 0.04);
  static const btn2Line = Color.fromRGBO(255, 255, 255, 0.22);
  static const accent = Color(0xFFFFFFFF);
  static const accentInk = Color(0xFF000000);
  static const typing = Color(0xFFFFFFFF);
  static const meBg = Color(0xFFFFFFFF);
  static const meInk = Color(0xFF000000);
  static const seal = Color(0xFFFFFFFF);
  static const sealInk = Color(0xFF000000);
  static const av1 = Color(0xFF2E2E2E);
  static const av2 = Color(0xFF4A4A4A);
  static const av3 = Color(0xFF3A3A3A);
  static const av4 = Color(0xFF5A5A5A);
  static const av5 = Color(0xFF262626);
  static const avInk = Color(0xFFFFFFFF);
  static const avLine = Color.fromRGBO(255, 255, 255, 0.07);
  static const avUnknown = Color(0xFF0E0E0E);
  static const avUnknownInk = Color(0xFF8C8C8C);
  static const caution = Color(0xFFFFCC00);
  static const cautionText = Color(0xFFFFCC00);
  static const cautionBg = Color(0xFF1F1A08);
  static const cautionLine = Color.fromRGBO(255, 204, 0, 0.42);
  static const cautionNoteInk = Color(0xFFFFE27A);
  static const warn = Color(0xFFFF6B1A);
  static const warnInk = Color(0xFF000000);
  static const warnText = Color(0xFFFF8A4C);
  static const warnChipBg = Color(0xFFFF6B1A);
  static const warnChipInk = Color(0xFF000000);
  static const cautionChipBg = Color.fromRGBO(255, 204, 0, 0);
  static const cautionChipInk = Color(0xFFFFCC00);
  static const cautionChipLine = Color(0xFFFFCC00);
  static const warnChipLine = Color.fromRGBO(255, 107, 26, 0);
  static const glass = Color.fromRGBO(24, 24, 24, 0.76);
  static const glassLine = Color.fromRGBO(255, 255, 255, 0.1);
  static const tabInk = Color(0xFF8C8C8C);
  static const tabOnInk = Color(0xFF000000);
  static const dotRing = Color(0xFF1A1A1A);
  static const fade0 = Color.fromRGBO(0, 0, 0, 0);
  static const fade1 = Color.fromRGBO(0, 0, 0, 0.92);
  static const bgChats = Color(0xFF000000);
  static const bgChat = Color(0xFF0E0E0E);
  static const head = Color.fromRGBO(14, 14, 14, 0.82);
  static const headLine = Color.fromRGBO(255, 255, 255, 0.08);
  static const dayBg = Color(0xFF1C1C1C);
  static const inBg = Color(0xFF232323);
  static const inInk = Color(0xFFFFFFFF);
  static const inMeta = Color(0xFF8A8A8A);
  static const ownBg = Color(0xFFFFFFFF);
  static const ownInk = Color(0xFF000000);
  static const ownMeta = Color.fromRGBO(0, 0, 0, 0.55);
  static const tick = Color(0xFF000000);
  static const vnBtn = Color.fromRGBO(255, 255, 255, 0.12);
  static const vnBar = Color(0xFF8C8C8C);
  static const ev = Color(0xFFFF6B1A);
  static const wallInk = Color.fromRGBO(255, 255, 255, 0.065);
  static const holdRing = Color(0xFFFF6B1A);
  static const holdTrack = Color.fromRGBO(255, 107, 26, 0.3);
  static const hintInk = Color(0xFFFFC4A3);
  static const markInk = Color(0xFFFF8A4C);
  static const wcard = Color(0xFFFF6B1A);
  static const wcardLine = Color(0xFFFF6B1A);
  static const wcardInk = Color(0xFF000000);
  static const wcardInk2 = Color(0xFF4A1D05);
  static const wcardIconBg = Color(0xFF000000);
  static const wcardIconInk = Color(0xFFFF6B1A);
  static const wcardPulse = Color.fromRGBO(255, 255, 255, 0.6);
  static const wbtn = Color(0xFFFFFFFF);
  static const wbtnInk = Color(0xFF000000);
  static const wbtn2 = Color(0xFFE8590F);
  static const wbtn2Line = Color(0xFFE8590F);
  static const wbtn2Ink = Color(0xFF000000);
  static const wpill = Color(0xFF24140A);
  static const wpillLine = Color.fromRGBO(255, 107, 26, 0.55);
  static const wpillIcon = Color(0xFFFF6B1A);
  static const wpillInk = Color(0xFFFFC4A3);
  static const wpillShow = Color(0xFFFFFFFF);
  static const bgCall = Color(0xFF060606);
  static const chipSafeBg = Color.fromRGBO(255, 255, 255, 0.06);
  static const chipSafeLine = Color.fromRGBO(255, 255, 255, 0.24);
  static const chipSafeInk = Color(0xFFFFFFFF);
  static const safe = Color(0xFFFFFFFF);
  static const callAv = Color(0xFF0E0E0E);
  static const callAvInk = Color(0xFFD4D4D4);
  static const d1 = Color.fromRGBO(255, 255, 255, 0.09);
  static const d2 = Color.fromRGBO(255, 255, 255, 0.07);
  static const d3 = Color.fromRGBO(255, 255, 255, 0.055);
  static const d4 = Color.fromRGBO(255, 255, 255, 0.042);
  static const d5 = Color.fromRGBO(255, 255, 255, 0.03);
  static const d6 = Color.fromRGBO(255, 255, 255, 0.018);
  static const discLine = Color.fromRGBO(255, 255, 255, 0.09);
  static const dock = Color.fromRGBO(255, 255, 255, 0.06);
  static const dockLine = Color.fromRGBO(255, 255, 255, 0.12);
  static const dockBtn = Color.fromRGBO(255, 255, 255, 0.1);
  static const dockOn = Color(0xFFFFFFFF);
  static const dockOnInk = Color(0xFF000000);
  static const end = Color(0xFFE5252B);
  static const endInk = Color(0xFFFFFFFF);
  static const bgCw = Color(0xFF060606);
  static const cwInk = Color(0xFFFFFFFF);
  static const cwInk2 = Color(0xFFEBCDBF);
  static const cwNv = Color(0xFFFFCC00);
  static const cwChipBg = Color.fromRGBO(255, 107, 26, 0.2);
  static const cwChipLine = Color.fromRGBO(255, 150, 90, 0.5);
  static const cwChipInk = Color(0xFFFFFFFF);
  static const cwSafe = Color(0xFFFF8A4C);
  static const cwD1 = Color.fromRGBO(255, 107, 26, 0.34);
  static const cwD2 = Color.fromRGBO(255, 92, 28, 0.24);
  static const cwD3 = Color.fromRGBO(250, 74, 34, 0.16);
  static const cwD4 = Color.fromRGBO(240, 58, 40, 0.11);
  static const cwD5 = Color.fromRGBO(229, 44, 44, 0.07);
  static const cwD6 = Color.fromRGBO(229, 37, 43, 0.04);
  static const cwDiscLine = Color.fromRGBO(255, 140, 90, 0.12);
  static const ripple = Color.fromRGBO(255, 255, 255, 0.8);
  static const cwAv = Color(0xFF0E0E0E);
  static const cwAvInk = Color(0xFFFFFFFF);
  static const edgeC = Color.fromRGBO(255, 255, 255, 0.34);
  static const cwEdge = Color.fromRGBO(255, 190, 150, 0.5);
  static const cwDock = Color.fromRGBO(255, 255, 255, 0.07);
  static const cwDockLine = Color.fromRGBO(255, 255, 255, 0.14);
  static const cwDockBtn = Color.fromRGBO(255, 255, 255, 0.1);
  static const cwEnd = Color(0xFFE5252B);
  static const cwEndInk = Color(0xFFFFFFFF);
  static const cwPulse = Color.fromRGBO(229, 37, 43, 0.55);
  static const cwCard = Color(0xFFFF6B1A);
  static const cwCardLine = Color(0xFFFF6B1A);
  static const cwCardInk = Color(0xFF000000);
  static const cwCardInk2 = Color(0xFF4A1D05);
  static const cwIconBg = Color(0xFF000000);
  static const cwIconInk = Color(0xFFFF6B1A);
  static const cwIconPulse = Color.fromRGBO(0, 0, 0, 0.45);
  static const cwBtn = Color(0xFFFFFFFF);
  static const cwBtnInk = Color(0xFF000000);
  static const cwBtn2 = Color(0xFFE8590F);
  static const cwBtn2Line = Color(0xFFE8590F);
  static const cwBtn2Ink = Color(0xFF000000);
  static const cwPill = Color.fromRGBO(255, 107, 26, 0.16);
  static const cwPillLine = Color.fromRGBO(255, 150, 90, 0.5);
  static const cwPillIcon = Color(0xFFFF6B1A);
  static const cwPillInk = Color(0xFFFFFFFF);
  static const cwPillShow = Color(0xFFFF8A4C);
  static const bgHelp = Color(0xFFC62828);
  static const helpInk = Color(0xFFFFFFFF);
  static const helpInk2 = Color.fromRGBO(255, 255, 255, 0.92);
  static const helpIconBg = Color(0xFFFFFFFF);
  static const helpIconInk = Color(0xFFC62828);
  static const helpTrack = Color.fromRGBO(0, 0, 0, 0.2);
  static const helpFill = Color(0xFFFFFFFF);
  static const helpCount = Color.fromRGBO(255, 255, 255, 0.92);
  static const helpRow = Color.fromRGBO(0, 0, 0, 0.16);
  static const helpRowLine = Color.fromRGBO(255, 255, 255, 0.14);
  static const helpDone = Color(0xFFFFFFFF);
  static const helpTick = Color(0xFFC62828);
  static const helpTodoLine = Color.fromRGBO(255, 255, 255, 0.6);
  static const helpDoneTitle = Color(0xFFFFFFFF);
  static const helpCur = Color(0xFFFFFFFF);
  static const helpCurInk = Color(0xFFC62828);
  static const helpCurLine = Color(0xFFFFFFFF);
  static const helpCurCta = Color(0xFFC62828);
  static const helpCurCtaInk = Color(0xFFFFFFFF);
  static const helpCta = Color(0xFFFFFFFF);
  static const helpCtaInk = Color(0xFFC21F25);
  static const bgShield = Color(0xFF000000);
  static const hero = Color(0xFFFFFFFF);
  static const heroLine = Color(0xFFFFFFFF);
  static const heroInk = Color(0xFF000000);
  static const orbBg = Color(0xFF000000);
  static const orbLine = Color(0xFF000000);
  static const orbStem = Color(0xFFFFFFFF);
  static const orbPulse = Color.fromRGBO(0, 0, 0, 0.3);
  static const heroChip = Color.fromRGBO(0, 0, 0, 0.06);
  static const heroChipInk = Color(0xFF000000);
  static const heroChipIcon = Color(0xFF000000);
  static const bgWelcome = Color(0xFF000000);
  static const logoT0 = Color(0xFFFFFFFF);
  static const logoT1 = Color(0xFFFFFFFF);
  static const logoT2 = Color(0xFFFFFFFF);
  static const logoGlow = Color(0xFFFFFFFF);
  static const logoStem = Color(0xFF000000);
  static const logoDot = Color(0xFFFF6B1A);
  static const logoHalo = Color(0xFFFF6B1A);
  static const welcomeInk2 = Color(0xFFA3A3A3);
  static const ph = Color.fromRGBO(255, 255, 255, 0.3);
  static const ownPh = Color.fromRGBO(0, 0, 0, 0.34);
  static const flagBg = Color.fromRGBO(255, 107, 26, 0.1);
  static const flagLine = Color(0xFFFF6B1A);
  static const warnPulse = Color.fromRGBO(255, 107, 26, 0.7);
  static const cta = Color(0xFFFFFFFF);
  static const ctaInk = Color(0xFF000000);

  /// The dashed edge around the picture of an unknown person.
  static const avUnknownEdge = Color.fromRGBO(255, 255, 255, .34);
  static const double avUnknownEdgeWidth = 1.5;

  /// The line under the marked words.
  static const markLine = Color(0xFFFF6B1A);
}

/// The light behind the circles of a call. Paint them in a square box.
abstract final class EdrakGlows {
  static const calm = RadialGradient(
    colors: [
      Color.fromRGBO(255, 255, 255, .13),
      Color.fromRGBO(255, 255, 255, .045),
      Color.fromRGBO(255, 255, 255, 0),
    ],
    stops: [0, .55, 1],
  );
  static const warning = RadialGradient(
    colors: [
      Color.fromRGBO(255, 107, 26, .46),
      Color.fromRGBO(229, 37, 43, .16),
      Color.fromRGBO(229, 37, 43, 0),
    ],
    stops: [0, .58, 1],
  );
}

/// A shadow with the numbers of the design, which are CSS numbers.
@immutable
class EdrakShadow {
  const EdrakShadow(this.color, {this.dy = 0, this.blur = 0, this.spread = 0});

  final Color color;
  final double dy;
  final double blur;
  final double spread;

  /// CSS blurs with half of its number and Flutter with its own formula, so the
  /// same number would look softer here.
  BoxShadow get box => BoxShadow(
    color: color,
    offset: Offset(0, dy),
    blurRadius: blur <= 1 ? 0 : (blur / 2 - .5) / .57735,
    spreadRadius: spread,
  );
}

abstract final class EdrakShadows {
  static const glass = EdrakShadow(
    Color.fromRGBO(0, 0, 0, .6),
    dy: 16,
    blur: 36,
  );

  /// The one pixel of light along the inner top edge of the glass.
  static const glassInnerTop = Color.fromRGBO(255, 255, 255, .06);
  static const warningCard = EdrakShadow(
    Color.fromRGBO(0, 0, 0, .55),
    dy: 12,
    blur: 28,
  );
  static const callWarningCard = EdrakShadow(
    Color.fromRGBO(0, 0, 0, .55),
    dy: 12,
    blur: 28,
  );
  static const helpHalo = EdrakShadow(
    Color.fromRGBO(255, 255, 255, .16),
    spread: 10,
  );
  static const logo = EdrakShadow(
    Color.fromRGBO(255, 255, 255, .07),
    dy: 14,
    blur: 30,
  );
}

abstract final class EdrakOpacity {
  /// Both are 0 in the approved look: the logo has no glow and no halo.
  static const double logoGlow = 0;
  static const double logoHalo = 0;
}

abstract final class EdrakSpace {
  static const double s2 = 2;
  static const double s4 = 4;
  static const double s6 = 6;
  static const double s8 = 8;
  static const double s10 = 10;
  static const double s12 = 12;
  static const double s14 = 14;
  static const double s16 = 16;
  static const double s20 = 20;

  static const double screenSide = 20;
  static const double listSide = 16;
  static const bubble = EdgeInsets.fromLTRB(12, 9, 12, 6);
}

abstract final class EdrakRadius {
  static const double pill = 999;
  static const double card = 28;
  static const double sheet = 26;
  static const double tile = 24;
  static const double row = 22;
  static const double small = 18;
  static const double snackbar = 14;

  static const bubbleTheirs = BorderRadius.only(
    topLeft: Radius.circular(20),
    topRight: Radius.circular(20),
    bottomRight: Radius.circular(20),
    bottomLeft: Radius.circular(6),
  );
  static const bubbleMine = BorderRadius.only(
    topLeft: Radius.circular(20),
    topRight: Radius.circular(20),
    bottomRight: Radius.circular(6),
    bottomLeft: Radius.circular(20),
  );
}

abstract final class EdrakTouch {
  /// Nothing that can be tapped is smaller, also when it looks smaller.
  static const double minTarget = 48;
}
