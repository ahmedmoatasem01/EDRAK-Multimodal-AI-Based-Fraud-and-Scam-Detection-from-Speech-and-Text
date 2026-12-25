import 'package:edrak/data/local/store.dart';
import 'package:edrak/data/local/store_data.dart';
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

/// A store that holds still, for pictures and for tests of one page.
class StillStore extends Store {
  StillStore(this.data);

  final StoreData data;

  @override
  StoreData build() => data;
}

/// [child] with [data] in the store.
Widget withData(StoreData data, Widget child) => ProviderScope(
  overrides: [storeProvider.overrideWith(() => StillStore(data))],
  child: child,
);
