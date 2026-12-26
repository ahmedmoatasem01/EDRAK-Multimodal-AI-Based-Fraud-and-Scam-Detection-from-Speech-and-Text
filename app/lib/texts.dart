/// The texts of `docs/COPY.md` that never change. A new text goes there first.
abstract final class Texts {
  // E.5, Welcome
  static const edrak = 'EDRAK';
  static const edrakArabic = 'إدراك';
  static const chatFreely = 'Chat freely.';
  static const weCatchTheScams = 'We catch the scams.';
  static const continueWithGoogle = 'Continue with Google';
  static const useEmail = 'Use email';

  // E.1, used more than once. The rest is in features/protection/warning_texts.dart.
  static const shared = 'I shared it';
  static const askOtp = 'your code';
  static const askPin = 'your PIN';
  static const askPassword = 'your password';
  static const askLogin = 'your login';
  static const askCard = 'your card details';
  static const askControl = 'control of your phone';

  // E.5
  static const search = 'Search';
  static const undo = 'Undo';
  static String blocked(String name) => '$name blocked';
  static String youBlocked(String name) => 'You blocked $name.';
  static const unblock = 'Unblock';
  static const block = 'Block';
  static const show = 'Show';
  static const typing = 'typing';
  static const looksLikeCode = 'Looks like a code. Hold to send.';
  static const protected = 'Protected';
  static const calling = 'Calling';
  static const ringing = 'Ringing';
  static const connecting = 'Connecting';
  static const busy = 'Busy';
  static const noAnswer = 'No answer';
  static const declined = 'Declined';
  static const callEnded = 'Call ended';
  static const hangUp = 'Hang up';
  static String theyWant(String thing) => 'They want $thing.';
  static const backToCall = 'Back to the call';
  static const flagged = 'Flagged';
  static const all = 'All';
  static const unread = 'Unread';
  static const yesterday = 'Yesterday';
  static const notChecked = 'Not checked';
  static const notVerified = 'Not verified';
  static String usesName(String name) => "Uses $name's name";
  static const notInContacts = 'Not in your contacts';
  static const chats = 'Chats';
  static const calls = 'Calls';
  static const missed = 'Missed';
  static String warnedAt(String time) => 'Warned, $time';
  static String missedAt(String time) => 'Missed, $time';
  static String declinedAt(String time) => 'Declined, $time';
  static String busyAt(String time) => 'Busy, $time';
  static String noAnswerAt(String time) => 'No answer, $time';
  static String minutes(int count) => '$count min';
  static const shield = 'Shield';
  static const call = 'Call';
  static const message = 'Message';

  // E.6
  static const sending = 'Sending';
  static const notSent = 'Not sent. Try again';
  static const noConnection = 'No connection. Try again.';
  static const offline = 'No connection. Messages wait here.';
  static const ok = 'OK';
  static const accountDeleted = 'This account was deleted.';
  static const noCalls = 'No calls yet.';
  static const noChats = 'No chats yet. Start one.';
  static const nothingFound = 'Nothing found.';
  static const today = 'Today';
  static const am = 'AM';
  static const pm = 'PM';
  static const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  static const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  // E.7, read aloud only
  static const warning = 'Warning';
  static const verified = 'Verified';
  static const hideWarning = 'Hide warning';
  static const sent = 'Sent';
  static const read = 'Read';
  static const playVoiceNote = 'Play voice note';
  static const pauseVoiceNote = 'Pause voice note';
  static const recordVoiceNote = 'Record a voice note';
  static const send = 'Send';
  static const holdToSend = 'Send. Hold for 1.5 seconds to send a code';
  static const back = 'Back';
  static String callPerson(String name) => 'Call $name';
  static const more = 'More';
  static const yourProfile = 'Your profile';
  static String unreadCount(int count) => '$count unread';
  static const newChat = 'New chat';
  static const newCall = 'New call';
  static const newAlert = 'Shield, new alert';
  static const backToChat = 'Back to chat';
  static const speaker = 'Speaker';
  static const mute = 'Mute';
  static const endCall = 'End call';
  static String voiceNote({required bool marked}) => marked
      ? 'Voice note. EDRAK marked the part with the request.'
      : 'Voice note';
  static const protectionOn = 'Protection is on';
  static const someChecksOff = 'Some checks are off';
  static const protectionOff = 'Protection is off';
  static const voiceNotes = 'Voice notes';
  static const on = 'On';
  static const basicChecks = 'Basic checks';
  static const recent = 'Recent';
  static const noWarnings = 'No warnings. Good.';
  static const caution = 'Caution';
  static const doTheseNow = 'Do these now.';
  static String progress(int done, int of) => '$done of $of';
  static String report(String name) => 'Report $name';
  static const reportScam = 'Report a scam';
  static const numberOnCard = 'Use the number on your card';
  static const close = 'Close';
  static String stepDone(int number) => 'Mark step $number as done';
  static String stepNotDone(int number) => 'Mark step $number as not done';
}
