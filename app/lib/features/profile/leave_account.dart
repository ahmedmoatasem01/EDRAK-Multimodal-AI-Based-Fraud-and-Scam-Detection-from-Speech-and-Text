import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:edrak/data/backend_provider.dart';
import 'package:edrak/data/local/keeper.dart';
import 'package:edrak/data/local/on_phone.dart';
import 'package:edrak/data/local/phone_files.dart';
import 'package:edrak/data/local/store.dart';
import 'package:edrak/data/push_address.dart';
import 'package:edrak/data/repositories/server_backend.dart';
import 'package:edrak/features/help/bank_number.dart';
import 'package:edrak/features/help/help_ticks.dart';
import 'package:edrak/platform/call_phone.dart';
import 'package:edrak/platform/pushes.dart';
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
  final pushes = container.read(pushesProvider);
  final calls = container.read(callPhoneProvider);
  final hasFile = container.read(keeperProvider) != null;
  router.go(page);
  container.read(accountHereProvider.notifier).change(here: false);
  container
    ..invalidate(backendProvider)
    ..invalidate(keeperProvider);
  // Nobody waits for it: it can take long without a connection.
  unawaited(PushAddressKeeper.forget(pushes, phone));
  unawaited(calls.forget());
  if (!forGood) return;
  // Not only the lists: the file with the chats goes too.
  if (hasFile) {
    await container.read(phoneFilesProvider).erase();
    await phone.write(ServerBackend.accountKey, null);
  }
  await ticks.forget();
  await phone.write(bankNumberKey, null);
}
