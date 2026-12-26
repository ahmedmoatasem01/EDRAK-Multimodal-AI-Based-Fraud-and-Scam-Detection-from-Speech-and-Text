import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:edrak/config.dart';
import 'package:edrak/data/backend_provider.dart';
import 'package:edrak/data/local/on_phone.dart';
import 'package:edrak/data/local/store.dart';
import 'package:edrak/data/models/values.dart';
import 'package:edrak/data/repositories/backend.dart';
import 'package:edrak/data/repositories/server_backend.dart';
import 'package:edrak/router.dart';
import 'package:edrak/texts.dart';

/// Which text the person agrees to. It changes with every new privacy text.
const consentVersion = '2026-12-draft';

/// The page after the sign-in. Joining is not finished without the consent, also when the app was closed in between.
Future<String> pageAfterSignIn(WidgetRef ref, {required bool isNew}) async {
  ref.read(accountHereProvider.notifier).change(here: true);
  await ref.read(onPhoneProvider).write(_joined, null);
  if (isNew) return Routes.join;
  final me = await ref.read(backendProvider).profile();
  if (me.consentVersion == null) return Routes.join;
  return me.displayName.isEmpty ? Routes.name : pageAfterJoining(ref);
}

const _joined = 'joined';

/// The first page of the app. Who signed in on this phone before goes to the chats, or on with joining.
Future<String> firstPage(OnPhone phone) async {
  if (Config.fakeBackend || !await ServerBackend.signedIn(phone)) {
    return Routes.welcome;
  }
  return await phone.read(_joined) == null ? Routes.join : Routes.chats;
}

/// The page that says why this account cannot come in, or null when the problem is another one.
String? closedAccountPage(BackendException error) => switch (error.code) {
  'suspended' => Routes.signedOut(SignedOutWhy.suspended),
  'deleted' => Routes.signedOut(SignedOutWhy.deleted),
  _ => null,
};

const _permissionsSeen = 'permissions_seen';

/// The permissions are asked once on every phone. "My profile" opens the page again.
Future<String> pageAfterJoining(WidgetRef ref) async {
  final phone = ref.read(onPhoneProvider);
  await phone.write(_joined, '1');
  if (await phone.read(_permissionsSeen) != null) return Routes.chats;
  await phone.write(_permissionsSeen, '1');
  return Routes.permissions;
}

/// The words for a problem that has no words of its own on the page.
String problemText(Object error) => switch (error) {
  BackendException(code: 'too_many_tries', :final retryAfter) =>
    Texts.tooManyTries((retryAfter.inSeconds / 60).ceil().clamp(1, 999)),
  BackendException() => Texts.wentWrong,
  _ => Texts.noConnection,
};

final _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s.]+$');

/// Only so far that a mistake is seen before it is sent.
bool looksLikeEmail(String text) => _email.hasMatch(text.trim());
