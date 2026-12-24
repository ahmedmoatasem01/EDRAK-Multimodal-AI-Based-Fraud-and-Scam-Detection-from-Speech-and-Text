/// The texts of `docs/COPY.md` that never change. A new text goes there first.
abstract final class Texts {
  // E.5
  static const search = 'Search';
  static const undo = 'Undo';
  static const show = 'Show';
  static const typing = 'typing';
  static const looksLikeCode = 'Looks like a code. Hold to send.';
  static const protected = 'Protected';
  static const flagged = 'Flagged';
  static const notChecked = 'Not checked';
  static const chats = 'Chats';
  static const calls = 'Calls';
  static const shield = 'Shield';
  static const call = 'Call';
  static const message = 'Message';

  // E.6
  static const sending = 'Sending';
  static const notSent = 'Not sent. Try again';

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
  static const newChat = 'New chat';
  static const newCall = 'New call';
  static const newAlert = 'Shield, new alert';
  static const speaker = 'Speaker';
  static const mute = 'Mute';
  static const endCall = 'End call';
  static String voiceNote({required bool marked}) => marked
      ? 'Voice note. EDRAK marked the part with the request.'
      : 'Voice note';
  static String stepDone(int number) => 'Mark step $number as done';
  static String stepNotDone(int number) => 'Mark step $number as not done';
}
