import 'package:edrak/data/local/store_data.dart';
import 'package:edrak/data/models/decision.dart';
import 'package:edrak/data/models/rest.dart';
import 'package:edrak/texts.dart';

/// What stands under the name in a chat and in a call (rule R10). Null for a person I saved.
({String text, bool careful})? standingOf(Contact person, Chat? chat) {
  if (person.verifiedBusiness) return (text: Texts.verified, careful: false);
  final decisions = [?chat?.current, ...?chat?.facts.values];
  bool has(Decision decision, String badge) =>
      decision.ui.badges.contains(badge);

  for (final decision in decisions) {
    final likeWhom = decision.reason?.facts['saved_contact'];
    if (has(decision, 'name_matches_saved_contact') && likeWhom is String) {
      return (text: Texts.usesName(likeWhom), careful: true);
    }
  }
  if (decisions.any((decision) => has(decision, 'unverified_brand_claim'))) {
    return (text: Texts.notVerified, careful: true);
  }
  if (person.saved) return null;
  return (text: Texts.notInContacts, careful: false);
}
