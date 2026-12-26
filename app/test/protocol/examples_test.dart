import 'dart:convert';
import 'dart:io';

import 'package:edrak/data/models/decision.dart';
import 'package:edrak/data/models/parts.dart';
import 'package:edrak/data/models/phone_message.dart';
import 'package:edrak/data/models/rest.dart';
import 'package:edrak/data/models/server_message.dart';
import 'package:edrak/data/models/values.dart';
import 'package:flutter_test/flutter_test.dart';

typedef Json = Map<String, dynamic>;

/// Reads a body into the model and gives it back as JSON.
typedef Reader = Object? Function(Object? body);

Reader one(Json Function(Json) read) =>
    (body) => read(body! as Json);
Reader many(Json Function(Json) read) =>
    (body) => [for (final entry in body! as List) read(entry as Json)];
Object? nothing(Object? body) {
  expect(body, isNull);
  return null;
}

/// For every example of a request: how the app reads what it sends and what comes back.
final Map<String, (Reader, Reader)> rest = {
  'auth.email.start': (one((j) => EmailStart.fromJson(j).toJson()), nothing),
  'auth.email.verify': (
    one((j) => EmailVerify.fromJson(j).toJson()),
    one((j) => SignedIn.fromJson(j).toJson()),
  ),
  'auth.google': (
    one((j) => GoogleSignIn.fromJson(j).toJson()),
    one((j) => SignedIn.fromJson(j).toJson()),
  ),
  'auth.refresh': (
    one((j) => RefreshRequest.fromJson(j).toJson()),
    one((j) => Tokens.fromJson(j).toJson()),
  ),
  'auth.logout': (one((j) => RefreshRequest.fromJson(j).toJson()), nothing),
  'me.get': (nothing, one((j) => Profile.fromJson(j).toJson())),
  'me.patch': (
    one((j) => NameChange.fromJson(j).toJson()),
    one((j) => Profile.fromJson(j).toJson()),
  ),
  'me.delete': (nothing, one((j) => {'status': j['status']})),
  'me.consent': (
    one((j) => Consent.fromJson(j).toJson()),
    one((j) => Profile.fromJson(j).toJson()),
  ),
  'me.device': (one((j) => PushAddress.fromJson(j).toJson()), nothing),
  'contacts.list': (nothing, many((j) => Contact.fromJson(j).toJson())),
  'contacts.find': (
    one((j) => EmailStart.fromJson(j).toJson()),
    one((j) => Person.fromJson(j).toJson()),
  ),
  'contacts.add': (
    one((j) => NewContact.fromJson(j).toJson()),
    one((j) => Contact.fromJson(j).toJson()),
  ),
  'contacts.change': (
    one((j) => SavedNameChange.fromJson(j).toJson()),
    one((j) => Contact.fromJson(j).toJson()),
  ),
  'contacts.remove': (nothing, one((j) => Contact.fromJson(j).toJson())),
  'blocks.add': (one((j) => Block.fromJson(j).toJson()), nothing),
  'blocks.remove': (nothing, nothing),
  'conversations.list': (
    nothing,
    many((j) => Conversation.fromJson(j).toJson()),
  ),
  'conversations.open': (
    one((j) => OpenConversation.fromJson(j).toJson()),
    one((j) => Conversation.fromJson(j).toJson()),
  ),
  'conversations.protection': (
    nothing,
    one((j) => Decision.fromJson(j).toJson()),
  ),
  'notes.send': (
    one((j) => NewNote.fromJson(j).toJson()),
    one((j) => SentNote.fromJson(j).toJson()),
  ),
  'notes.audio': (nothing, nothing),
  'notes.received': (nothing, nothing),
  'calls.start': (
    one((j) => NewCall.fromJson(j).toJson()),
    one((j) => StartedCall.fromJson(j).toJson()),
  ),
  for (final step in ['answer', 'decline', 'cancel', 'end'])
    'calls.$step': (nothing, one((j) => CallStateAnswer.fromJson(j).toJson())),
  'calls.notice': (
    one((j) => CallNotice.fromJson(j).toJson()),
    one((j) => CallStateAnswer.fromJson(j).toJson()),
  ),
  'calls.join': (nothing, one((j) => CallAccess.fromJson(j).toJson())),
  'calls.get': (nothing, one((j) => CallInfo.fromJson(j).toJson())),
  'reports.person': (
    one((j) => Report.fromJson(j).toJson()),
    one((j) => SavedReport.fromJson(j).toJson()),
  ),
  'reports.missed_scam': (
    one((j) => Report.fromJson(j).toJson()),
    one((j) => SavedReport.fromJson(j).toJson()),
  ),
  'sandbox.actions': (one((j) => SandboxAction.fromJson(j).toJson()), nothing),
  'config': (nothing, one((j) => ServerConfig.fromJson(j).toJson())),
};

const fromPhone = {
  'hello',
  'message.send',
  'ack',
  'read',
  'typing',
  'feedback',
  'ping',
};

Map<String, Json> examples(String folder) => {
  for (final file in Directory(
    '../contracts/fixtures/$folder',
  ).listSync().whereType<File>())
    file.uri.pathSegments.last.replaceFirst('.json', ''):
        jsonDecode(file.readAsStringSync()) as Json,
};

void main() {
  final phone = examples('phone');
  final requests = examples('rest');

  Json live(String name) => {...phone[name]!};
  Decision decision(String name) =>
      (ServerMessage.parse(live('item.decision.$name'))! as DecisionItem)
          .decision;

  group('live messages', () {
    for (final MapEntry(key: name, value: json) in phone.entries) {
      test(name, () {
        if (fromPhone.contains(name)) {
          expect(PhoneMessage.fromJson(json).toJson(), json);
        }
        if (!fromPhone.contains(name) || name == 'typing') {
          final message = ServerMessage.parse(json);
          expect(message, isNotNull);
          expect(message, isNot(isA<UnknownItem>()));
          expect(message!.toJson(), json);
        }
      });
    }
  });

  group('requests', () {
    for (final MapEntry(key: name, value: json) in requests.entries) {
      test(name, () {
        if (name == 'health') return; // for the team, the app never asks for it
        if (name.startsWith('error.')) {
          final error = json['error'] as Json;
          expect(ErrorDetail.fromJson(error).toJson(), error);
          return;
        }
        final (request, answer) = rest[name]!;
        expect(request(json['request']), json['request']);
        expect(answer(json['answer']), json['answer']);
      });
    }
  });

  group('a newer server', () {
    test('unknown fields change nothing', () {
      for (final MapEntry(key: name, value: json) in phone.entries) {
        if (fromPhone.contains(name) && name != 'typing') continue;
        expect(
          ServerMessage.parse({...json, 'new_field': 1})!.toJson(),
          json,
          reason: name,
        );
      }
    });

    test('an unknown type is ignored', () {
      expect(ServerMessage.parse({'type': 'surprise'}), isNull);
    });

    test('an unknown kind of item can still be acknowledged', () {
      final item = ServerMessage.parse({
        'type': 'item',
        'kind': 'surprise',
        'item_id': 'i1',
        'x': 1,
      });
      expect((item! as UnknownItem).itemId, 'i1');
    });

    test(
      'an unknown state of a part counts as off, and so does a missing one',
      () {
        final parts = Parts.fromJson({'chats': 'on', 'links': 'half'});
        expect(parts.chats, PartState.on);
        expect([
          parts.links,
          parts.voiceNotes,
          parts.calls,
        ], everyElement(PartState.off));
      },
    );

    test('an unknown risk of a link counts as high', () {
      final json = {
        'event_id': 'e',
        'start': 0,
        'end': 1,
        'site': 'a.example',
        'risk': 'odd',
      };
      expect(MessageLink.fromJson(json).risk, LinkRisk.high);
    });
  });

  group('decisions', () {
    test('by time: the message keeps what the phone knows', () {
      final byTime = decision('by_time');
      expect(byTime.level, Level.safe);
      expect([
        byTime.checked,
        byTime.links,
        byTime.marks,
      ], everyElement(isNull));
    });

    test('not checked is not the same as safe', () {
      expect(decision('not_checked').checked, isFalse);
      expect(decision('safe').checked, isTrue);
    });

    test('a voice note is marked by time', () {
      final voice = decision('warn_voice_note');
      expect(voice.noteId, isNotNull);
      expect(voice.marks!.single.fromS, lessThan(voice.marks!.single.toS!));
    });

    test('a place after an emoji is counted as Dart counts', () {
      final golden = jsonDecode(
        File('../contracts/golden/EDRAK_golden_v0.json').readAsStringSync(),
      ) as Json;
      final conversation = (golden['conversations'] as List)
          .cast<Json>()
          .firstWhere((c) => c['id'] == 'G18');
      final text =
          ((conversation['events'] as List).first as Json)['text'] as String;
      final mark = decision('caution_emoji').marks!.single;
      expect(text.substring(mark.start!, mark.end!), '3,000 EGP');
    });

    test('help now names what was done', () {
      expect(
        decision('help_now').help!.items.first.action,
        RiskyAction.transferValue,
      );
    });

    test('nothing is ever shown to the other person', () {
      for (final name in phone.keys.where(
        (name) => name.startsWith('item.decision.'),
      )) {
        expect(
          decision(name.replaceFirst('item.decision.', '')).ui.showToOtherParty,
          isFalse,
        );
      }
    });
  });

  test('times are read as UTC', () {
    final ready = ServerMessage.parse(live('ready'))! as Ready;
    expect(ready.serverTime, DateTime.utc(2026, 12, 4, 18));
  });
}
