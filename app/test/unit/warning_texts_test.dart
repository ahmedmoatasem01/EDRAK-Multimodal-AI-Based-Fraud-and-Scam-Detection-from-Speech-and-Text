import 'dart:io';

import 'package:edrak/data/models/decision.dart';
import 'package:edrak/data/models/values.dart';
import 'package:edrak/features/help/help_steps.dart';
import 'package:edrak/features/protection/warning_texts.dart';
import 'package:flutter_test/flutter_test.dart';

import '../picture_data.dart';

/// The rows of the first table below [heading] in `docs/COPY.md`, without its star marks.
List<List<String>> table(String heading, {int skip = 0}) {
  final lines = File('../docs/COPY.md').readAsLinesSync();
  final from = lines.indexWhere((line) => line.startsWith(heading));
  expect(from, isNonNegative, reason: heading);
  final tables = <List<List<String>>>[];
  var inside = false;
  for (final line in lines.skip(from + 1)) {
    if (line.startsWith('## ')) break;
    if (!line.startsWith('|')) {
      inside = false;
      continue;
    }
    if (!inside) tables.add([]);
    inside = true;
    final cells = line.split('|');
    tables.last.add([
      for (final cell in cells.sublist(1, cells.length - 1))
        cell.replaceAll(RegExp('[*`]'), '').trim(),
    ]);
  }
  return tables[skip].skip(2).toList();
}

/// The objects a row of the table stands for, as facts.
List<Map<String, dynamic>> factsOf(String cell) => switch (cell) {
  'MONEY, send' => [
    {'object_type': 'MONEY', 'action': 'TRANSFER_VALUE'},
  ],
  'MONEY, receive or pass on' => [
    {'object_type': 'MONEY', 'action': 'RECEIVE_OR_FORWARD_FUNDS'},
  ],
  _ => [
    for (final name in cell.split(', '))
      {'object_type': name == 'empty' ? null : name},
  ],
};

void main() {
  test('the card says what table E.1 says', () {
    final rows = table('## E.1');
    final seen = <Ask>{};
    for (final [objects, title, line, done, thing] in rows) {
      for (final facts in factsOf(objects)) {
        final ask = Ask.ofFacts(facts);
        seen.add(ask);
        final texts = cardTexts(
          warning(facts: {...facts, 'rule_line': 'A rule.'}),
        );
        expect(texts.title, title, reason: objects);
        expect(texts.done, done, reason: objects);
        expect(ask.thing, thing, reason: objects);
        expect(texts.line, switch (line) {
          'Reason line (E.2)' => "You can't be sure who this is.",
          'Link line (E.2)' => 'The site is new or hidden.',
          _ => line,
        }, reason: objects);
      }
    }
    expect(seen, Ask.values.toSet());
  });

  test('the headings of Help now are those of table E.4', () {
    for (final [objects, title, _] in table('## E.4')) {
      if (objects == 'ACCESS_ID, REMOTE_ACCESS') {
        expect(Ask.accessId.helpTitle, title);
      }
      for (final facts in factsOf(objects)) {
        expect(Ask.ofFacts(facts).helpTitle, title, reason: objects);
      }
    }
  });

  test('the steps of Help now are those of table E.4', () {
    var before = '';
    for (final [objects, _, cell] in table('## E.4')) {
      final rows = cell == 'The same three rows' ? before : before = cell;
      final asks = objects == 'ACCESS_ID, REMOTE_ACCESS'
          ? [Ask.accessId, Ask.remoteAccess]
          : [for (final facts in factsOf(objects)) Ask.ofFacts(facts)];
      for (final ask in asks) {
        expect(
          [
            for (final step in HelpStep.of(ask))
              step.calls ? '${step.text} (C)' : step.text,
          ],
          rows.split('/').map((row) => row.trim()),
          reason: objects,
        );
      }
    }
  });

  test('two things give the steps of both, no row twice, never of a third', () {
    List<String> texts(List<Ask> done) => [
      for (final row in helpRows(done)) row.step.text,
    ];
    expect(texts([Ask.pin, Ask.card, Ask.otp]), [
      'Call your bank',
      'Block the card',
      'Change the PIN',
      'Check recent payments',
    ]);
    expect(helpRows([Ask.pin]).first, isNot(helpRows([Ask.card]).first));
  });

  test('the first fact that fits makes the reason line, table E.2', () {
    const facts = <String, Map<String, dynamic>>{
      'A link with medium or high risk': {
        'link': {'shared_host': true},
      },
      'saved_contact': {'saved_contact': '{name}'},
      'claims_to_be': {'claims_to_be': '{name}'},
      'Rushing': {
        'tactics': ['URGENCY_SCARCITY'],
      },
      'Scaring': {
        'tactics': ['FEAR_INTIMIDATION'],
      },
      'Easy money': {
        'tactics': ['PHANTOM_RICHES'],
      },
      'Secret': {
        'tactics': ['ISOLATION_SECRECY'],
      },
      '"Don\'t check"': {
        'tactics': ['ANTI_VERIFICATION'],
      },
      'Nothing else': {},
    };
    final rows = table('## E.2', skip: 1);
    expect(rows.map((row) => row.first), facts.keys);
    for (final (i, [name, text]) in rows.indexed) {
      // Everything further down the table is there too, and must not win.
      final all = <String, dynamic>{'object_type': 'MONEY'};
      final tactics = <dynamic>[];
      for (final row in rows.skip(i)) {
        final more = facts[row.first]!;
        tactics.addAll(more['tactics'] as List<dynamic>? ?? const []);
        all.addAll(more);
      }
      if (tactics.isNotEmpty) all['tactics'] = tactics.reversed.toList();
      expect(
        cardTexts(warning(facts: all)).line,
        text == 'The link line' ? 'It is on a free site builder.' : text,
        reason: name,
      );
    }
  });

  test('the link line, table E.2', () {
    String line(Map<String, dynamic> link) =>
        cardTexts(warning(facts: {'object_type': 'OTP', 'link': link})).line;
    final texts = [for (final row in table('## E.2')) row.last];
    expect(line({'domain_age_days': 1}), 'The site is 1 day old.');
    texts[1] = texts[1].split(' (').first;
    expect(texts, [
      line({'lookalike_of': '{site}', 'domain_age_days': 2}),
      line({'domain_age_days': 7, 'shared_host': true}).replaceAll('7', '{n}'),
      line({'domain_age_days': 30, 'shared_host': true}),
      line({'domain_age_days': 400, 'shared_host': false}),
    ]);
  });

  test('card details without a rule show the reason', () {
    const facts = {'object_type': 'CARD', 'claims_to_be': 'Horizon Bank'};
    expect(
      cardTexts(warning(facts: facts)).line,
      'Horizon Bank is not verified.',
    );
  });

  test('the pill and the short line of each caution, table E.3', () {
    for (final [template, text, short] in table('## E.3')) {
      final decision = warning(
        level: Level.caution,
        template: template,
        facts: const {
          'object_type': 'OTP',
          'claims_to_be': '{name}',
          'saved_contact': '{name}',
        },
      );
      expect(
        cautionText(decision.reason),
        text.replaceAll('{thing}', 'your code'),
        reason: template,
      );
      expect(
        shortText(decision),
        short.replaceAll('{thing}', 'your code'),
        reason: template,
      );
    }
    expect(
      cautionText(const Reason(template: 'caution:early_tip', facts: {})),
      "Says it's a company. Not verified. Share nothing.",
    );
  });

  test('what this app does not know still gives words', () {
    final decision = warning(
      level: Level.caution,
      template: 'caution:from_next_year',
      facts: const {'object_type': 'HOUSE_KEYS', 'action': 'THROW'},
    );
    expect(
      cautionText(decision.reason),
      'They want something risky. Check who they are first.',
    );
    expect(shortText(decision), 'Asked for something risky');
    expect(cardTexts(decision).title, 'Stop and check first');
  });

  test('the buttons belong to the request the card speaks about', () {
    Slot slot(String id, ObjectType object, Level level) => Slot(
      slotId: id,
      action: null,
      objectType: object,
      status: 'pending',
      level: level,
    );
    expect(
      slotIdOf(
        warning(
          slots: [
            slot('s1', ObjectType.money, Level.warn),
            slot('s2', ObjectType.otp, Level.warn),
          ],
        ),
      ),
      's2',
    );
    expect(slotIdOf(warning()), isNull);
  });
}
