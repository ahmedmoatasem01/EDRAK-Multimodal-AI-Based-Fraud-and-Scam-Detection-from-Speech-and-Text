import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The pushes that the person tapped. A push holds only ids (rule R5), so all that comes from here is the id of a chat.
abstract interface class PushTaps {
  /// The chat of the push that started the app. Null when the app was opened in another way.
  Future<String?> first();

  /// The chats of the pushes tapped while the app runs.
  Stream<String> get later;
}

final pushTapsProvider = Provider<PushTaps>((_) => const _NoPushYet());

/// The pushes themselves come with task 5.7.
class _NoPushYet implements PushTaps {
  const _NoPushYet();

  @override
  Future<String?> first() async => null;

  @override
  Stream<String> get later => const Stream.empty();
}
