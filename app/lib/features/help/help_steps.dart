import 'package:edrak/features/protection/warning_texts.dart';

/// The rows of table E.4 in `docs/COPY.md`.
enum HelpStep {
  internetOff('Turn off the internet on this phone'),
  uninstall('Uninstall the app they asked for'),
  callFromOther('Call your bank from another phone'),
  callBankOrApp('Call your bank or the app', calls: true),
  changeYourPassword('Change your password'),
  signOut('Sign out other devices'),
  callBank('Call your bank', calls: true),
  blockCard('Block the card'),
  changePin('Change the PIN'),
  changePassword('Change the password'),
  callSupport('Call the official support number'),
  checkPayments('Check recent payments'),
  callBankOrWallet('Call your bank or wallet', calls: true),
  stopTransfer('Ask them to stop the transfer'),
  keepChat('Keep this chat'),
  sendNothing('Send nothing more'),
  tellBankOrWallet('Tell your bank or wallet', calls: true),
  tellBank('Tell your bank', calls: true),
  watchName('Watch for accounts, SIMs or loans in your name'),
  tellPolice('Tell the police if it is misused'),
  turnBackOn('Turn it back on'),
  callCompany('Call the company on its official number');

  const HelpStep(this.text, {this.calls = false});

  final String text;

  /// The row has the "Call" button, for the number of my bank.
  final bool calls;

  static List<HelpStep> of(Ask ask) => switch (ask) {
    Ask.accessId ||
    Ask.remoteAccess ||
    Ask.app => const [internetOff, uninstall, callFromOther],
    Ask.otp => const [callBankOrApp, changeYourPassword, signOut],
    Ask.pin => const [callBank, blockCard, changePin],
    Ask.password || Ask.login => const [changePassword, signOut, callSupport],
    Ask.card => const [callBank, blockCard, checkPayments],
    Ask.sendMoney => const [callBankOrWallet, stopTransfer, keepChat],
    Ask.passMoneyOn => const [sendNothing, tellBankOrWallet, keepChat],
    Ask.nationalId || Ask.photos => const [tellBank, watchName, tellPolice],
    Ask.setting => const [turnBackOn, callBank],
    Ask.verification => const [callCompany],
    Ask.link || Ask.iban || Ask.other => const [callCompany, keepChat],
  };
}

/// One row, and what it is for: "Call your bank" about a PIN is another step than the one about a card a day later.
typedef HelpRow = ({Ask ask, HelpStep step});

/// The steps for the first two of [done], the most urgent first, no row twice.
List<HelpRow> helpRows(List<Ask> done) {
  final seen = <HelpStep>{};
  return [
    for (final ask in done.take(2))
      for (final step in HelpStep.of(ask))
        if (seen.add(step)) (ask: ask, step: step),
  ];
}
