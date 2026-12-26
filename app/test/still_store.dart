import 'package:edrak/data/backend_provider.dart';
import 'package:edrak/data/local/store.dart';
import 'package:edrak/data/local/store_data.dart';
import 'package:edrak/data/models/decision.dart';
import 'package:edrak/data/models/rest.dart';
import 'package:edrak/data/models/values.dart';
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

/// A store that holds still, for pictures and for tests of one page.
class StillStore extends Store {
  StillStore(this.data);

  final StoreData data;

  /// What the page told the server about its warnings.
  final feedbacks = <(FeedbackKind, String?)>[];

  @override
  StoreData build() => data;

  @override
  void feedback(Decision decision, FeedbackKind kind, {String? slotId}) =>
      feedbacks.add((kind, slotId));

  @override
  void typing(String conversationId, {required bool on}) {}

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

/// [child] with [data] in the store.
Widget withData(StoreData data, Widget child) => ProviderScope(
  overrides: [
    storeProvider.overrideWith(() => StillStore(data)),
    clockProvider.overrideWithValue(() => pictureTime),
  ],
  child: child,
);
