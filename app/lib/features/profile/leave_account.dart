import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:edrak/data/backend_provider.dart';
import 'package:edrak/data/local/on_phone.dart';
import 'package:edrak/data/local/store.dart';
import 'package:edrak/features/help/bank_number.dart';
import 'package:edrak/features/help/help_ticks.dart';
import 'package:edrak/router.dart';

/// Takes the account off this phone and goes to [page]. [forGood]: the next person who signs in must find nothing of it.
Future<void> forgetAccount(
  ProviderContainer container,
  GoRouter router, {
  String page = Routes.welcome,
  bool forGood = true,
}) async {
  final phone = container.read(onPhoneProvider);
  final ticks = container.read(helpTicksProvider.notifier);
  router.go(page);
  container.read(accountHereProvider.notifier).change(here: false);
  container.invalidate(backendProvider);
  if (!forGood) return;
  await ticks.forget();
  await phone.write(bankNumberKey, null);
}
