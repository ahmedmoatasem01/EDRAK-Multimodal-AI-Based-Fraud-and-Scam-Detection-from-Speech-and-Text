import 'package:edrak/data/local/store_data.dart';
import 'package:edrak/data/models/decision.dart';
import 'package:edrak/data/models/values.dart';
import 'package:edrak/features/chat/link_sheet.dart';
import 'package:edrak/features/chat/links.dart';
import 'package:edrak/texts.dart';
import 'package:flutter_test/flutter_test.dart';

import '../picture_data.dart' show warning;

ChatLine lineOf(String text, {String event = 'e'}) => ChatLine(
  id: event,
  eventId: event,
  mine: false,
  at: DateTime.utc(2026),
  text: text,
  state: LineState.sent,
);

MessageLink linkIn(
  String text,
  String part,
  LinkRisk risk, {
  String event = 'e',
  String site = 'site.example',
}) => MessageLink(
  eventId: event,
  start: text.indexOf(part),
  end: text.indexOf(part) + part.length,
  site: site,
  risk: risk,
);

void main() {
  List<FoundLink> look(String text) => linksOf(const Chat('c'), lineOf(text));

  test('the phone finds a link before the server has answered', () {
    for (final (text, link, site) in [
      ('see https://a.example/x?y=1.', 'https://a.example/x?y=1', 'a.example'),
      ('(www.b.example)', 'www.b.example', 'www.b.example'),
      ('HTTP://C.example!', 'HTTP://C.example', 'c.example'),
      (
        'ادخل على https://d.example/دخول، الآن',
        'https://d.example/دخول',
        'd.example',
      ),
      // Everything before the @ is only a name.
      (
        'https://bank.example@evil.example/a',
        'https://bank.example@evil.example/a',
        'evil.example',
      ),
      ('🙂 https://e.example', 'https://e.example', 'e.example'),
    ]) {
      final found = look(text).single;
      expect(found.text, link);
      expect(text.substring(found.start, found.end), link);
      expect(found.site, site);
      expect(riskLine(found), Texts.linkNotChecked);
      expect(found.address, isNotNull);
    }
    expect(look('Call me at 5.30, not a.m.'), isEmpty);
    expect(look('https://'), isEmpty);
    expect(look('https://a.example and www.b.example'), hasLength(2));
  });

  test('a sign that turns the reading direction ends a link', () {
    expect(
      look('https://a.example/\u202Egpj.exe').single.text,
      'https://a.example/',
    );
  });

  const text = 'Go to https://site.example/a or www.other.example now';
  Chat chat(List<MessageLink> links, {Map<String, dynamic>? facts}) {
    final base = warning(facts: {'object_type': 'LINK', 'link': ?facts});
    final decision = Decision.fromJson({
      ...base.toJson(),
      'event_id': 'e',
      'links': [for (final link in links) link.toJson()],
    });
    return Chat('c', facts: {'e': decision}, lines: [lineOf(text)]);
  }

  final risky = linkIn(text, 'https://site.example/a', LinkRisk.high);

  test('what the server says comes first, the rest is not checked yet', () {
    final links = linksOf(chat([risky]), lineOf(text));
    expect(
      [for (final link in links) riskLine(link)],
      [Texts.linkNew, Texts.linkNotChecked],
    );
    // Rule of the plan: nothing to open when the risk is high.
    expect(links.first.address, isNull);
    expect(links.last.address, Uri.parse('https://www.other.example'));
  });

  test('"Copies" only when the reason can mean no other link', () {
    const facts = {'lookalike_of': 'bank.example'};
    expect(
      riskLine(linksOf(chat([risky], facts: facts), lineOf(text)).first),
      Texts.linkCopies('bank.example'),
    );
    final other = linkIn(
      text,
      'www.other.example',
      LinkRisk.medium,
      site: 'other.example',
    );
    final two = linksOf(chat([risky, other], facts: facts), lineOf(text));
    expect({for (final link in two) riskLine(link)}, {Texts.linkNew});
    expect(two.last.address, isNotNull);
  });

  test('places that do not fit the text are left out', () {
    const wrong = MessageLink(
      eventId: 'e',
      start: 40,
      end: 400,
      site: 'x.example',
      risk: LinkRisk.low,
    );
    final links = linksOf(chat([wrong]), lineOf(text));
    expect([for (final link in links) link.risk], [null, null]);
  });
}
