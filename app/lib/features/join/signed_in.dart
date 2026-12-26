import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:edrak/data/backend_provider.dart';
import 'package:edrak/data/local/on_phone.dart';
import 'package:edrak/data/local/store.dart';
import 'package:edrak/data/repositories/backend.dart';
import 'package:edrak/router.dart';
import 'package:edrak/texts.dart';

/// Which text the person agrees to. It changes with every new privacy text.
const consentVersion = '2026-12-draft';

/// The proof of Google that this person signs in. Null when they closed the window. The fake back end takes anything,
/// Google's own window comes with task 4.5.
final googleTokenProvider = Provider<Future<String?> Function()>(
  (_) =>
      () async => '',
);

/// The page after the sign-in. Joining is not finished without the consent, also when the app was closed in between.
Future<String> pageAfterSignIn(WidgetRef ref, {required bool isNew}) async {
  ref.read(accountHereProvider.notifier).change(here: true);
  if (isNew) return Routes.join;
  final me = await ref.read(backendProvider).profile();
  if (me.consentVersion == null) return Routes.join;
  return me.displayName.isEmpty ? Routes.name : pageAfterJoining(ref);
}

const _permissionsSeen = 'permissions_seen';

/// The permissions are asked once on every phone. "My profile" opens the page again.
Future<String> pageAfterJoining(WidgetRef ref) async {
  final phone = ref.read(onPhoneProvider);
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
