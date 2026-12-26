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
  static const recording = 'Recording';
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
  static const yourEmail = 'Your email';
  static const sendCode = 'Send code';
  static String enterCode(String email) =>
      'Enter the 6 digits we sent to $email';
  static const sendAgain = 'Send again';
  static const codeSent = 'Code sent.';
  static String wrongCode(int left) =>
      'Wrong code. $left ${left == 1 ? 'try' : 'tries'} left.';
  static const oldCode = 'This code is too old. Send a new one.';
  static String tooManyTries(int minutes) =>
      'Too many tries. Wait $minutes ${minutes == 1 ? 'minute' : 'minutes'}.';

  /// In the place of a name that is empty.
  static const noName = 'No name';
  static const slow = 'This takes longer than usual.';

  /// Read aloud only.
  static const loading = 'Loading';
  static const you = 'You';
  static const markedWords = 'EDRAK marked words in this message.';
  static const wentWrong = 'Something went wrong. Try again.';
  static const enterInvite = 'Enter your invite code';
  static const wrongInvite = 'This invite does not work.';
  static const continueOn = 'Continue';
  static const beforeYouStart = 'Before you start';
  static const draft = 'Draft';
  static const privacy = [
    'EDRAK checks messages, voice notes and calls for scams, the ones you get '
        'and the ones you send.',
    'The audio of calls is not recorded. Messages and voice notes are deleted '
        'from our server when they were delivered and checked.',
    'Codes, card numbers and other private numbers are hidden in what EDRAK '
        'keeps of a check. That is deleted after 90 days.',
    'Only you see your warnings.',
    'These services help us. Google Firebase and Apple wake the app. Google '
        'signs you in, if you choose it. An email service gets your address '
        'to send the code. Site registries get the names of sites in links, '
        'and Google Safe Browsing gets a shortened code of them. TestFlight, '
        'Firebase or Google Play know your email if you install the app from '
        'them. None of them gets your messages. A hosting company holds the '
        'encrypted disk of our server.',
    'You can delete your account at any time. Its data is deleted within 7 '
        'days.',
  ];
  static const adult = 'I am 18 or older';
  static const mayCheck = 'EDRAK may check my messages, voice notes and calls';
  static const agree = 'I agree';
  static const notNow = 'Not now';
  static const needsOk = 'EDRAK needs your OK';
  static const needsOkWhy =
      'EDRAK can only protect you when it may check your messages, voice notes '
      'and calls. You also have to be 18 or older. Without this you cannot '
      'join.';
  static const leave = 'Leave';
  static const yourName = 'Your name';
  static const nameSeen = 'People see this name in chats and calls.';
  static const addByEmail = 'Add by email';
  static const noContacts = 'No contacts yet. Add one.';
  static const theirEmail = 'Their email';
  static const find = 'Find';
  static const noAccount = 'No EDRAK account with this email';
  static const saveAs = 'Save as';
  static const save = 'Save';
  static String ownName(String name) => 'Their own name: $name';
  static const verifiedBusiness = 'Verified business';
  static const officialSites = 'Official sites';
  static const removeContact = 'Remove from contacts';
  static const bankNumber = "Your bank's number";
  static const bankNumberStays = 'It stays on this phone. Help now calls it.';
  static const callsAndNotifications = 'Calls and notifications';
  static const blockedPeople = 'Blocked people';
  static const nobodyBlocked = 'Nobody is blocked.';
  static const privacyTitle = 'Privacy';
  static const about = 'About';
  static String version(String version) => 'EDRAK $version';
  static const licences = 'Licences';
  static const signOut = 'Sign out';
  static const signOutWhat = 'This deletes your chats from this phone.';
  static const deleteAccount = 'Delete my account';
  static const deleteAccountWhat =
      'This deletes your account and its data within 7 days. Chats on other '
      "people's phones stay.";
  static const delete = 'Delete';
  static const cancel = 'Cancel';
  static const noticeChecked =
      'EDRAK checks this call for scams. The audio is not recorded.';
  static const noticeNotChecked = 'This call is not checked for scams.';
  static const accept = 'Accept';
  static const decline = 'Decline';
  static const answer = 'Answer';
  static const reconnecting = 'Reconnecting';
  static const linkNew = 'New or hidden site';
  static String linkCopies(String site) => 'Copies $site';
  static const linkNotChecked = 'Not checked yet';
  static const linkNoRisk = 'No risk found';
  static const copy = 'Copy';
  static const open = 'Open';
  static const notScam = 'Not a scam';
  static const reportIt = 'Report';
  static const thanksSaved = 'Thanks. Saved.';
  static const pushCall = 'EDRAK call';
  static const pushMessage = 'New message';

  /// Apple's own page of a call has one line for a name.
  static String callerNotSaved(String name) => '$name (not in your contacts)';
  static const pushChannel = 'Messages';

  /// During a call the app itself shows the line of the push about another chat.
  static const warningElsewhere = 'Check this chat before you reply';

  /// On the phone's line during a call. The Android part holds a copy of it, and of three others.
  static const runningCall = 'Call in progress';
  static const letRing = 'Let EDRAK ring';
  static const notificationsWhy = 'Notifications, so calls can ring';
  static const microphoneWhy = 'Microphone, for calls and voice notes';
  static const fullScreenWhy = 'Full-screen calls, so a locked phone can ring';
  static const noNotifications =
      'Without notifications, calls do not ring. Warnings stay inside the app.';
  static const noMicrophone =
      'Without the microphone, you cannot call or record voice notes.';
  static const noFullScreen =
      'Without this, a call on a locked phone may stay unseen.';
  static const allow = 'Allow';
  static const settings = 'Settings';
  static const testRing = 'Test ring';
  static const stop = 'Stop';
  static const rings = 'It rings for 10 seconds.';
  static const noRing = 'Nothing rang. Try again.';
  static String makerStops(String maker) =>
      'Some $maker phones stop apps in the background';
  static const samsungHelp =
      'In the settings open Battery, then Background usage limits. Add EDRAK '
      'to the apps that never sleep.';
  static const xiaomiHelp =
      'In the app settings turn on Autostart. Under Battery saver choose No '
      'restrictions. Under Other permissions allow Show on Lock screen.';
  static const oppoHelp =
      'In the app settings open Battery usage. Allow background activity and '
      'auto launch.';
  static const vivoHelp =
      'In the app settings open Permissions and turn on Autostart. Under '
      'Battery allow background use.';
  static const infinixHelp =
      'Open Phone Master, then Auto-start. Turn on EDRAK.';
  static const openSettings = 'Open settings';
  static const doTheseNow = 'Do these now.';
  static String progress(int done, int of) => '$done of $of';
  static String report(String name) => 'Report $name';
  static const reportScam = 'Report a scam';
  static const updateNeeded = 'Update EDRAK to go on';
  static const otherPhone = 'You signed in on another phone';
  static const otherPhoneNotYou =
      'Not you? Sign in here again. That signs the other phone out.';
  static const suspended = 'This account is suspended';
  static const yourAccountDeleted = 'Your account was deleted';
  static const signInAgain = 'Please sign in again';
  static const testPayment = 'Test payment';
  static const testNote =
      'This is only a test. No money moves, and nothing you type is kept.';
  static const amount = 'Amount';
  static const pay = 'Pay';
  static const testCode = 'Test code';
  static const whichChat = 'Which chat?';
  static const whichMessage = 'Which message?';
  static const nothingToReport = 'No messages to report.';
  static const reasonScam = "It's a scam";
  static const reasonFake = 'Fake identity';
  static const reasonAbuse = 'Abuse';
  static const reasonOther = 'Something else';
  static const numberOnCard = 'Use the number on your card';
  static const close = 'Close';
  static String stepDone(int number) => 'Mark step $number as done';
  static String stepNotDone(int number) => 'Mark step $number as not done';
}
