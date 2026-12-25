import 'package:edrak/texts.dart';

/// Phones that may stop EDRAK in the background, and what to change there. The menus differ between versions. Task 7.4
/// checks them on real phones.
class PhoneMaker {
  const PhoneMaker(this.name, this.help);

  final String name;
  final String help;

  /// [maker] is the name the phone gives itself. Null when there is nothing to do.
  static PhoneMaker? of(String maker) => switch (maker.trim().toLowerCase()) {
    'samsung' => const PhoneMaker('Samsung', Texts.samsungHelp),
    'xiaomi' ||
    'redmi' ||
    'poco' => const PhoneMaker('Xiaomi', Texts.xiaomiHelp),
    'oppo' => const PhoneMaker('Oppo', Texts.oppoHelp),
    'realme' => const PhoneMaker('Realme', Texts.oppoHelp),
    'vivo' => const PhoneMaker('Vivo', Texts.vivoHelp),
    'infinix' || 'infinix mobility limited' => const PhoneMaker(
      'Infinix',
      Texts.infinixHelp,
    ),
    _ => null,
  };
}
