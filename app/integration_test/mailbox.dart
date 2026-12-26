import 'dart:convert';
import 'dart:io';

/// Mailpit, the mailbox of a laptop, as an Android emulator sees it.
const _mailbox = String.fromEnvironment(
  'EDRAK_TEST_MAILBOX',
  defaultValue: 'http://10.0.2.2:8025',
);

Future<Map<String, dynamic>> _get(String address) async {
  final client = HttpClient();
  try {
    final answer = await (await client.getUrl(Uri.parse(address))).close();
    final text = await answer.transform(utf8.decoder).join();
    return jsonDecode(text) as Map<String, dynamic>;
  } finally {
    client.close();
  }
}

/// The newest code for this made-up address, when it is not [old].
Future<String> codeFor(String email, {String? old}) async {
  for (var tries = 0; tries < 50; tries++) {
    final found = await _get('$_mailbox/api/v1/search?query=to:$email');
    final mails = found['messages'] as List;
    if (mails.isNotEmpty) {
      final id = (mails.first as Map)['ID'];
      final mail = await _get('$_mailbox/api/v1/message/$id');
      final code = (mail['Text'] as String).substring(0, 6);
      if (code != old) return code;
    }
    await Future<void>.delayed(const Duration(milliseconds: 200));
  }
  throw StateError('no email came');
}

/// What `tools/other_phone.py` left for this test. The first word is an invite.
List<String> get given =>
    File('/data/data/com.edrakteam.edrak/files/test')
        .readAsStringSync()
        .trim()
        .split(' ');
