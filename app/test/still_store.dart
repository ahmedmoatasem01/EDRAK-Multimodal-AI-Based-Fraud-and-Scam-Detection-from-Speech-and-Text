import 'package:edrak/data/backend_provider.dart';
import 'package:edrak/data/local/on_phone.dart';
import 'package:edrak/data/local/store.dart';
import 'package:edrak/data/local/store_data.dart';
import 'package:edrak/data/models/decision.dart';
import 'package:edrak/data/models/rest.dart';
import 'package:edrak/data/models/values.dart';
import 'package:edrak/data/repositories/backend.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const me = Profile(
  accountId: 'me',
  displayName: 'Nour Hassan',
  verifiedBusiness: false,
  status: AccountStatus.active,
  consentVersion: '1',
);

/// The moment of the approved pictures: a Friday, 9:41.
final pictureTime = DateTime(2026, 12, 25, 9, 41);

/// Puts other content in every picture, for the tests with the longest and strangest content.
StoreData Function(StoreData data) contentOfPictures = (data) => data;

/// A store that holds still, for pictures and for tests of one page.
class StillStore extends Store {
  StillStore(StoreData data) : data = contentOfPictures(data);

  final StoreData data;

  /// What the page told the server about its warnings.
  final feedbacks = <(FeedbackKind, String?)>[];

  @override
  StoreData build() => data;

  @override
  Future<void> feedback(
    Decision decision,
    FeedbackKind kind, {
    String? slotId,
  }) async => feedbacks.add((kind, slotId));

  /// Two answers: somebody new, or nobody.
  @override
  Future<Contact> findPerson(String email) async => email == 'hr@mail.example'
      ? const Contact(
          accountId: 'hr',
          displayName: 'HR Department',
          savedName: null,
          verifiedBusiness: false,
          officialDomains: [],
          blocked: false,
          conversationId: null,
        )
      : throw const BackendException('not_found');

  @override
  void typing(String conversationId, {required bool on}) {}

  @override
  Future<void> lookAt(String conversationId) async {}

  @override
  Future<bool> block(String accountId, {Decision? from}) =>
      _blocked(accountId, true);

  @override
  Future<bool> unblock(String accountId) => _blocked(accountId, false);

  Future<bool> _blocked(String accountId, bool blocked) async {
    final person = state.people[accountId]!.copyWith(blocked: blocked);
    state = state.copyWith(people: {...state.people, accountId: person});
    return true;
  }
}

/// What the phone keeps, in the memory of the test.
class MemoryPhone implements OnPhone {
  MemoryPhone([Map<String, String>? values]) : values = values ?? {};

  final Map<String, String> values;

  /// The storage cannot be opened now.
  bool locked = false;

  @override
  Future<String?> read(String key) async => locked ? null : values[key];

  @override
  Future<String?> need(String key) async =>
      locked ? throw PlatformException(code: 'locked') : values[key];

  @override
  Future<void> keep(String key, String value) async =>
      locked ? throw PlatformException(code: 'locked') : values[key] = value;

  @override
  Future<void> clear() async =>
      locked ? throw PlatformException(code: 'locked') : values.clear();

  @override
  Future<void> write(String key, String? value) async {
    if (value == null) {
      values.remove(key);
    } else {
      values[key] = value;
    }
  }
}

/// [child] with [data] in the store.
Widget withData(StoreData data, Widget child, {OnPhone? phone}) =>
    ProviderScope(
      overrides: [
        onPhoneProvider.overrideWithValue(phone ?? MemoryPhone()),
        storeProvider.overrideWith(() => StillStore(data)),
        clockProvider.overrideWithValue(() => pictureTime),
      ],
      child: child,
    );
