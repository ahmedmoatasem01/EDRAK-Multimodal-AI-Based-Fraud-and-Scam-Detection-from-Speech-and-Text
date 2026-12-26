import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:edrak/data/local/on_phone.dart';

/// Where "My profile" keeps the number of my bank (task 2.16).
const bankNumberKey = 'bank_number';

/// Opens the phone's own dialler with a number in it. The person starts the call. False when this device has none.
final diallerProvider = Provider<Future<bool> Function(String number)>(
  (_) => (number) async {
    try {
      return await launchUrl(Uri(scheme: 'tel', path: number));
    } on PlatformException {
      return false;
    }
  },
);

/// False when no number is saved, or when this device cannot call.
Future<bool> callMyBank(WidgetRef ref) async {
  final dial = ref.read(diallerProvider);
  final number = await ref.read(onPhoneProvider).read(bankNumberKey);
  if (number == null || number.trim().isEmpty) return false;
  return dial(number.trim());
}
