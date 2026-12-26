import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:edrak/data/backend_provider.dart';
import 'package:edrak/data/local/on_phone.dart';
import 'package:edrak/data/local/store.dart';
import 'package:edrak/features/help/bank_number.dart';
import 'package:edrak/features/help/help_ticks.dart';
import 'package:edrak/router.dart';

/// Takes everything of the account off this phone and goes to [page]. The next person who signs in must not find it.
Future<void> forgetAccount(
  BuildContext context,
  WidgetRef ref, {
  String page = Routes.welcome,
}) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final phone = ref.read(onPhoneProvider);
  final ticks = ref.read(helpTicksProvider.notifier);
  GoRouter.of(context).go(page);
  container.read(accountHereProvider.notifier).change(here: false);
  container.invalidate(backendProvider);
  await ticks.forget();
  await phone.write(bankNumberKey, null);
}
