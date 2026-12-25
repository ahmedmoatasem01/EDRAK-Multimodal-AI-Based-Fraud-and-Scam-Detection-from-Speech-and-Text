import 'package:edrak/data/models/decision.dart';
import 'package:edrak/data/models/values.dart';
import 'package:edrak/texts.dart';

/// Turns a decision into the words of `docs/COPY.md`, E.1 to E.4. The server sends a template and facts, never a text for
/// the screen. What this app does not know gets the general words, never none.

/// What the person asks for: one row of table E.1 and the heading of E.4.
enum Ask {
  otp(
    Texts.askOtp,
    Texts.shared,
    "Don't share the code",
    'No bank or friend needs it.',
    'You shared your code',
  ),
  pin(
    Texts.askPin,
    Texts.shared,
    "Don't share your PIN",
    'No bank ever asks for it.',
    'You shared your PIN',
  ),
  password(
    Texts.askPassword,
    Texts.shared,
    "Don't share your password",
    'No real support asks for it.',
    'You shared your password',
  ),
  login(
    Texts.askLogin,
    Texts.shared,
    "Don't share your login",
    'No real support asks for it.',
    'You shared your login',
  ),
  card(
    Texts.askCard,
    Texts.shared,
    "Don't send card details",
    'Real payments use a payment page.',
    'You shared your card',
  ),
  accessId(
    Texts.askControl,
    Texts.shared,
    "Don't share the access ID",
    'It lets them control your phone.',
    'You gave access',
  ),
  remoteAccess(
    Texts.askControl,
    'I gave access',
    "Don't give access",
    'No support team needs your phone.',
    'You gave access',
  ),
  app(
    'you to install an app',
    'I installed it',
    "Don't install the app",
    'It could control your phone.',
    'You installed the app',
  ),
  sendMoney(
    'your money',
    'I sent it',
    "Don't send money yet",
    null,
    'You sent money',
  ),
  passMoneyOn(
    'you to pass money on',
    'I did it',
    "Don't pass money on",
    'No real job asks for this.',
    'You handled their money',
  ),
  iban(
    'your account number',
    Texts.shared,
    "Don't share the account number",
    null,
    'You did what they asked',
  ),
  link(
    'you to open a link',
    'I opened it',
    "Don't open the link",
    null,
    'You did what they asked',
  ),
  nationalId(
    'your ID',
    'I sent it',
    "Don't send your ID",
    'It can be used in your name.',
    'You sent your ID',
  ),
  photos(
    'your photos',
    'I sent them',
    "Don't send photos",
    'They can be used in your name.',
    'You sent photos',
  ),
  setting(
    'you to turn off a setting',
    'I turned it off',
    'Keep the setting on',
    'No real company asks for this.',
    'You turned off a setting',
  ),
  verification(
    'you to skip a check',
    'I skipped it',
    "Don't skip the check",
    'No real company asks for this.',
    'You skipped a check',
  ),
  other(
    'something risky',
    'I did it',
    'Stop and check first',
    null,
    'You did what they asked',
  );

  const Ask(this.thing, this.done, this.title, this.line, this.helpTitle);

  /// "They want {thing}."
  final String thing;

  /// The second button.
  final String done;
  final String title;

  /// Null: the line depends on the facts.
  final String? line;

  /// The heading of Help now when it already happened.
  final String helpTitle;

  static Ask of(ObjectType? object, RiskyAction? action) => switch (object) {
    ObjectType.otp => otp,
    ObjectType.pin => pin,
    ObjectType.password => password,
    ObjectType.accountLogin => login,
    ObjectType.card => card,
    ObjectType.accessId => accessId,
    ObjectType.remoteAccess => remoteAccess,
    ObjectType.app => app,
    ObjectType.money when action == RiskyAction.receiveOrForwardFunds =>
      passMoneyOn,
    ObjectType.money => sendMoney,
    ObjectType.iban => iban,
    ObjectType.link => link,
    ObjectType.nationalId => nationalId,
    ObjectType.photos => photos,
    ObjectType.setting => setting,
    ObjectType.verification => verification,
    ObjectType.channel || ObjectType.other || null => other,
  };

  static Ask ofFacts(Map<String, dynamic> facts) =>
      of(_object(facts['object_type']), _action(facts['action']));

  static ObjectType? _object(Object? name) =>
      Slot.fromJson({..._empty, 'object_type': name}).objectType;

  static RiskyAction? _action(Object? name) =>
      Slot.fromJson({..._empty, 'action': name}).action;

  static const _empty = {
    'slot_id': '',
    'action': null,
    'object_type': null,
    'status': '',
    'level': 'SAFE',
  };
}

/// What the reason of [decision] is about. For things that were handed over it is the most urgent one.
Ask askOf(Decision decision) {
  final facts = decision.reason?.facts ?? const <String, dynamic>{};
  return facts['object_type'] == null && decision.level == Level.helpNow
      ? doneThings(decision).first
      : Ask.ofFacts(facts);
}

/// The two lines of the orange card.
({String title, String line, String done}) cardTexts(Decision decision) {
  final facts = decision.reason?.facts ?? const <String, dynamic>{};
  final ask = Ask.ofFacts(facts);
  final link = facts['link'] as Map<String, dynamic>?;
  final line = switch (ask) {
    _ when link != null => _linkLine(link),
    Ask.link => _linkLine(const {}),
    // The card was asked together with a link, so no rule speaks about it.
    Ask.card when facts['rule_line'] == null => _reasonLine(facts),
    _ => ask.line ?? _reasonLine(facts),
  };
  return (title: ask.title, line: line, done: ask.done);
}

String _linkLine(Map<String, dynamic> link) => switch (link) {
  {'lookalike_of': final String site} => 'It copies $site.',
  {'domain_age_days': final num days} when days < 30 =>
    days.round() == 1
        ? 'The site is 1 day old.'
        : 'The site is ${days.round()} days old.',
  {'shared_host': true} => 'It is on a free site builder.',
  _ => 'The site is new or hidden.',
};

String _reasonLine(Map<String, dynamic> facts) {
  if (facts['saved_contact'] case final String name) {
    return "New account with $name's name.";
  }
  if (facts['claims_to_be'] case final String name) {
    return '$name is not verified.';
  }
  final tactics = facts['tactics'];
  for (final MapEntry(:key, :value) in const {
    'URGENCY_SCARCITY': 'They are rushing you.',
    'FEAR_INTIMIDATION': 'They are trying to scare you.',
    'PHANTOM_RICHES': 'Easy money is a common trick.',
    'ISOLATION_SECRECY': 'They want you to keep it secret.',
    'ANTI_VERIFICATION': 'They told you not to check.',
  }.entries) {
    if (tactics is List && tactics.contains(key)) return value;
  }
  return "You can't be sure who this is.";
}

/// The yellow pill between the messages. Null when [reason] is not a caution.
String? cautionText(Reason? reason) {
  if (reason == null) return null;
  final facts = reason.facts;
  final thing = Ask.ofFacts(facts).thing;
  final company = facts['claims_to_be'] as String? ?? 'a company';
  return switch (reason.template) {
    'caution:request' => 'They want $thing. Check who they are first.',
    'caution:new_contact_request' =>
      'New contact wants $thing. Check who they are first.',
    'caution:known_contact' => 'Unusual for them? Check on their usual number.',
    'caution:known_contact_done' =>
      'You may have done it. Not sure it was right? Call your bank.',
    'caution:move_channel' => "Stay here. EDRAK can't protect you there.",
    'caution:young_link' => 'New or hidden site. Enter nothing there.',
    'caution:unclear_words' => 'Hard to hear. Share nothing yet.',
    'caution:dropped_request' => "It looked like a scam. Don't do it.",
    'caution:early_tip' => "Says it's $company. Not verified. Share nothing.",
    'caution:name_match' => switch (facts['saved_contact']) {
      final String name =>
        "New account with $name's name. Check on their usual number.",
      _ => 'They want $thing. Check who they are first.',
    },
    'caution:language_not_checked' =>
      "EDRAK can't check this language yet. Send no codes or money.",
    // A caution of a newer server.
    final template when template.startsWith('caution:') =>
      'They want $thing. Check who they are first.',
    _ => null,
  };
}

/// The heading and the full reason of the details sheet. The reason is the one text that the server writes.
({String title, String text}) detailTexts(Decision decision) => (
  title: decision.level == Level.warn
      ? cardTexts(decision).title
      : shortText(decision),
  text: decision.text.isNotEmpty
      ? decision.text
      : cautionText(decision.reason) ?? cardTexts(decision).line,
);

/// The short line in the pill of a closed warning, on Shield and in the list of calls.
String shortText(Decision decision) {
  final reason = decision.reason;
  final facts = reason?.facts ?? const <String, dynamic>{};
  final thing = Ask.ofFacts(facts).thing;
  final asked = thing.startsWith('you to ')
      ? 'Asked $thing'
      : 'Asked for $thing';
  return switch (reason?.template) {
    'help_now:done_request' || 'help_now:handed_over' => helpTitle(decision),
    'caution:known_contact' => 'Unusual request',
    'caution:known_contact_done' => 'Done, not sure',
    'caution:move_channel' => 'Asked to switch apps',
    'caution:young_link' => 'Sent a new or hidden site',
    'caution:unclear_words' => 'Unclear request',
    'caution:dropped_request' => 'Took a request back',
    'caution:early_tip' =>
      'Claimed to be ${facts['claims_to_be'] ?? 'a company'}',
    'caution:name_match' when facts['saved_contact'] is String =>
      "Uses ${facts['saved_contact']}'s name",
    'caution:language_not_checked' => Texts.notChecked,
    _ => asked,
  };
}

/// What was done, the most urgent first. Before the server has answered "I already did it", the request itself counts.
List<Ask> doneThings(Decision decision) {
  final items = decision.help?.items ?? const <HelpItem>[];
  if (items.isNotEmpty) {
    return [for (final item in items) Ask.of(item.objectType, item.action)];
  }
  final facts = decision.reason?.facts ?? const <String, dynamic>{};
  if (facts['objects'] case final List<dynamic> objects
      when objects.isNotEmpty) {
    return [
      for (final object in objects) Ask.ofFacts({'object_type': object}),
    ];
  }
  return [Ask.ofFacts(facts)];
}

String helpTitle(Decision decision) => doneThings(decision).first.helpTitle;

/// The request that the buttons of a warning belong to.
String? slotIdOf(Decision decision) {
  final facts = decision.reason?.facts ?? const <String, dynamic>{};
  final ask = Ask.ofFacts(facts);
  final open = decision.slots.where(
    (slot) => slot.level.index >= Level.caution.index,
  );
  for (final slot in open) {
    if (Ask.of(slot.objectType, slot.action) == ask) return slot.slotId;
  }
  return open.firstOrNull?.slotId;
}

/// Whether two decisions tell the person the same thing.
bool saysTheSame(Decision a, Decision b) =>
    a.level == b.level && shortText(a) == shortText(b);
