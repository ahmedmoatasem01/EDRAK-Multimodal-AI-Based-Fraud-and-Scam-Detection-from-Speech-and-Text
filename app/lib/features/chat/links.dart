import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:edrak/data/local/store_data.dart';
import 'package:edrak/data/models/decision.dart';
import 'package:edrak/data/models/values.dart';

/// Hands an address to the phone's browser. Only a tap on "Open" may call this: EDRAK itself never opens, fetches or
/// previews a link. False when it did not work.
final linkOpenerProvider = Provider<Future<bool> Function(Uri address)>(
  (_) => (address) async {
    try {
      return await launchUrl(address, mode: LaunchMode.externalApplication);
    } on PlatformException {
      return false;
    }
  },
);

/// A link in a message as the person sees it.
class FoundLink {
  const FoundLink({
    required this.start,
    required this.end,
    required this.text,
    required this.site,
    this.risk,
    this.copies,
  });

  final int start;
  final int end;

  /// As it stands in the message.
  final String text;
  final String site;

  /// Null: the server has not said anything about it.
  final LinkRisk? risk;

  /// The official site that this one looks like.
  final String? copies;

  /// What "Open" opens. Null when nothing may be opened.
  Uri? get address {
    if (risk == LinkRisk.high) return null;
    final uri = Uri.tryParse(text.contains('://') ? text : 'https://$text');
    if (uri == null || uri.host.isEmpty) return null;
    return uri.isScheme('https') || uri.isScheme('http') ? uri : null;
  }
}

/// Up to a space or a sign that turns the reading direction around.
final _looksLikeLink = RegExp(
  r'(?:https?://|\bwww\.)[^\s<>"\u200E\u200F\u202A-\u202E\u2066-\u2069]+',
  caseSensitive: false,
);
final _endOfSentence = RegExp(r'''[.,;:!?)\]}'»،؛؟]+$''');

/// The links of [line], in their order. The server knows them best. Until it has answered the phone looks itself, so that
/// a tap can say "Not checked yet".
List<FoundLink> linksOf(Chat chat, ChatLine line) {
  final text = line.text;
  if (text == null) return const [];
  final decision = chat.facts[line.eventId];
  final links = [
    for (final link in decision?.links ?? const <MessageLink>[])
      if (link.eventId == line.eventId &&
          link.start >= 0 &&
          link.start < link.end &&
          link.end <= text.length)
        FoundLink(
          start: link.start,
          end: link.end,
          text: text.substring(link.start, link.end),
          site: link.site,
          risk: link.risk,
          copies: _copiesOf(chat, link, decision!),
        ),
  ];
  for (final match in _looksLikeLink.allMatches(text)) {
    final found = match[0]!.replaceFirst(_endOfSentence, '');
    final end = match.start + found.length;
    if (links.any((link) => link.start < end && match.start < link.end)) {
      continue;
    }
    final uri = Uri.tryParse(found.contains('://') ? found : 'https://$found');
    links.add(
      FoundLink(
        start: match.start,
        end: end,
        text: found,
        site: uri == null || uri.host.isEmpty ? found : uri.host,
      ),
    );
  }
  return links..sort((a, b) => a.start.compareTo(b.start));
}

/// The reason of a decision speaks about one link of the chat and does not say which. So its site counts only when there
/// is no second link it could mean.
String? _copiesOf(Chat chat, MessageLink link, Decision decision) {
  if (link.risk == LinkRisk.low) return null;
  final risky = {
    for (final fact in chat.facts.values)
      for (final other in fact.links ?? const <MessageLink>[])
        if (other.risk != LinkRisk.low) other.site,
  };
  if (risky.length != 1) return null;
  final facts = decision.reason?.facts['link'];
  return facts is Map ? facts['lookalike_of'] as String? : null;
}
