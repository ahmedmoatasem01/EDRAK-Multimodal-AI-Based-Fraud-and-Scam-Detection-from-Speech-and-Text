# Decisions

What was decided, when, and why. New decisions go at the bottom of the second table.

## Decisions of the plan (24 December 2026)

| # | Decision | Reason |
|---|---|---|
| AD-1 | Flutter instead of native Android | C1, section 2 |
| AD-2 | One repository for app, server, listener and AI package | One contract, one CI, one place |
| AD-3 | Own accounts with email codes, and Google on Android. No outside account service | User data stays with us (SEC-05) |
| AD-4 | Email only on iPhone | Q10 |
| AD-5 | One active phone per account | R1 |
| AD-6 | The engine runs for both people of a chat | Either person can be the victim |
| AD-7 | The copied rules stay unchanged as rule pack 1.2; card builder, masking and links get live versions; the engine follows R7 | Phase 6 |
| AD-8 | The listener is a separate process that connects outwards | The speech model runs on the laptop with the GPU |
| AD-9 | The listener uses the plain LiveKit client SDK, not LiveKit Agents | We only need the two audio tracks |
| AD-10 | Ringing uses our own small Kotlin and Swift parts, not a ready call package | The ready package has many open issues, adds camera rights to an audio app, and cannot show our notice |
| AD-11 | Read ticks, typing, marked words, link places and the ready reason text are part of the phone protocol only | They are in the UI but not in contracts v1.2 |
| AD-12 | A blocked person is not told | Telling a scammer helps the scammer |

### Documents to update after the team agrees

| Document | What |
|---|---|
| Design | A1 (Flutter; the call card has "End call" and "I shared it" instead of "Call the official number"; the public server); A2 (AD-9); A13; §9.1 (missed events come from the queue, not by `seq`); §9.4 (Q7); §9.6 (locked iPhone); the fixes L1 to L10 |
| M6 | Component C-01, the technology table, the external services list (email, Firebase, Apple), the deployment row, the SLOT key |
| SRS | NFR-U03 on iPhone; FR-15, US-06 and UC-03 step 3 (they follow a link to its end, while the design never opens links); FR-09 and FR-14 (no part in the design) |

## Decisions made during the work

| Date | Task | Decision | Reason |
|---|---|---|---|
| 2026-12-24 | 0.1 | Q2: the main repository stays **public**. The default of the plan was private | The project owner chose it when asked. iPhone builds in CI are then free and `main` can be protected. The ownership question (A15.12) is still open, and everything that is pushed can be read by anyone |
| 2026-12-24 | 0.1 | The other defaults of section 3A are used as they are | Nobody changed them |
| 2026-12-24 | 0.6 | `httpx` is 0.28.1, not 0.29.0 as in Appendix D | `firebase-admin` 7.8.0 asks for exactly 0.28.1. HTTP/2 for Apple push works in it too |
| 2026-12-24 | 0.6 | The language stand-in never calls a message in Arabic letters "checked English", also when it has one or two words. **To confirm by the team:** design 9.3 says that every message of fewer than three words is `en` | "Send the code" is two words in Arabic. As `en` it would look checked, against C8 and C9. For Latin letters the design rule is kept |
| 2026-12-24 | 0.5 | Gradle comes as the "bin" package with a fixed checksum, not "all" | It is 100 MB smaller. The rest is only source code and documentation |
| 2026-12-24 | 0.5 | `material_ui` 1.1.0 is added to the app packages | Flutter 3.50 keeps its Material widgets in this package, and `flutter create` adds it |
| 2026-12-24 | 0.7 | The iPhone job also runs when its own file changes in a pull request | GitHub can start a job by hand only after the file is on `main` |
| 2026-12-24 | 0.9 | Builds in CI use no key and no Firebase file | This proves on every change that a clone without any secret builds |
| 2026-12-24 | 0.10 | Commits and pull requests carry no line about Claude | Asked by the repository owner |
| 2026-12-24 | 0.5 | The app is built against Android 37 (`compileSdk`), and core library desugaring is on. The target stays 36 | `flutter_local_notifications` and `permission_handler` ask for both |
| 2026-12-24 | 0.5 | Gradle may use 2 GB of memory, not 8 GB as in the Flutter template | On a laptop with 16 GB, Gradle, an emulator and Docker together filled the memory, and the Windows page file then filled the disk |
| 2026-12-24 | 0.10 | `main` is not protected on GitHub yet. The rule stands in `README.md` | The repository owner said "not now" |
| 2026-12-25 | 1.1 | Less motion is on when Android's "Remove animations" **or** the iPhone's "Reduce Motion" is on | Flutter reports them as two different flags. Reading only the usual one would ignore the iPhone setting |
| 2026-12-25 | 1.1 | A shadow keeps the blur number of `tokens.json`, and the app converts it when it paints | The numbers are CSS numbers. The same number in Flutter looks softer |
| 2026-12-25 | 0.10 | The pull request of phase 0 was merged without a review and before its last iPhone check. This is an exception to the rule in `README.md` | The repository owner decided it. GitHub had no free Mac twice, so the check never started. It had passed on the commit before, and only `docs/PROGRESS.md` changed after that |
| 2026-12-25 | 1.2 | The app icon is the black tile with the white "!" and the orange dot, from `00_brand.png`. The white tile stays the logo inside the app. Approved on 2026-12-25 | The brand picture shows it as the icon. Android also gets the one-colour version for themed icons |
| 2026-12-25 | 1.2 | The approved pictures are not inside the app. `EDRAK_SHEET=1 flutter test test/goldens/sheet_test.dart` draws every part of the gallery beside its picture into `app/build/gallery/` | Flutter can only bundle files of `app/`, and copies would also go into the pilot build |
| 2026-12-25 | 1.2 | Icons that are in no picture: pause, microphone off, one tick for "sent". Approved on 2026-12-25 | Voice notes, Mute and read ticks need them. They are drawn from the approved ones |
| 2026-12-25 | 1.3 | States that are in no picture: button off, "Not checked" in a call, the sheet, the empty lists. Approved on 2026-12-25 | The plan needs them. They use only the colours and sizes of `tokens.json` |
| 2026-12-25 | 1.3 | Every text style sets its letter spacing, also when it is 0 | Material adds its own spacing otherwise, and texts got 3 % wider than in the pictures |
| 2026-12-25 | 1.3 | Texts that are only read aloud are in `docs/COPY.md`, E.7. Approved on 2026-12-25 | Buttons with only an icon need a name for screen readers |
| 2026-12-25 | 1.4 | States that are in no picture: one tick, "Sending", "Not sent. Try again", "Not checked", own and playing voice notes, Arabic bubbles, two-line caution, the microphone during a call. Approved on 2026-12-25 | The plan needs them. They use only the colours and sizes of `tokens.json` |
| 2026-12-25 | 1.4 | With a screen reader, a code is sent with its own long press, not with the 1.5 seconds | A screen reader does not pass on how long the finger stays. Its long press is already a separate, deliberate action |
| 2026-12-25 | 1.5 | The round button on Calls shows the call icon ("New call"), not the keypad dots of picture `02c`. The dock has no keypad either | Plan 2.2 and Q6: EDRAK calls contacts, not numbers |
| 2026-12-25 | 1.5 | The running-out circle of a call warning (`callRipple`, 900 ms) is in `motion.dart` but not in `tokens.json` | It is in the approved call screen, but the list of movements does not name it |
| 2026-12-25 | 1.5 | The text of the footer grows up to double size, and the capsule gets a little smaller when it still does not fit | Capsule and round button share one line. Icons and read-aloud names stay complete |
| 2026-12-25 | 1.6 | The workflow `goldens` makes the pictures for the picture tests on Linux and offers them as a download. A person looks at them and commits them | Nothing on Windows can make them. A workflow that commits by itself could hide a wrong change |
| 2026-12-25 | 1.7 | `tools/make_fixtures.py` makes the example messages from the golden set with the copied rules. Nobody edits them by hand: a test compares them | So the warnings in the examples are what the rules really decide |
| 2026-12-25 | 1.7 | The Dart test does not read the listener's examples, only the Python test does | The app never sees a listener message, so models for them would be unused code |
| 2026-12-25 | 1.7 | The app reads values it does not know in the careful way: an unknown state of a part is "off", an unknown link risk is "high", an unknown item is acknowledged and shows nothing | Rule R10, and a newer server must not break an older app |
| 2026-12-25 | 1.7 | Appendix C left some shapes open, and the schema now fixes them: the fields of `GET /me`, of a contact and of a chat, the body of `PUT /me/device`, and the names of the REST error codes | The app and the server need the same names. Please look at them in the review |
| 2026-12-25 | 1.8 | The one interface between the app and a server is `app/lib/data/repositories/backend.dart`: the requests and the live connection of Appendix C. The fake back end fills it now, the real one in 4.9 and 5.9 | Everything above it, such as sending again and the order of warnings, is written once and tested on the fake one |
| 2026-12-25 | 1.8 | The scripts play golden conversations: G05 normal, G01 bank in a chat, G02 bank in a call, G18 friend asks for money, G06 look-alike link, G07 Arabic, G04 offline, G26 slow, G15 and G10 a part not checking. The levels come from the copied rules, also after "I already did it" | The fake back end must not invent a warning that the real one would never give |
| 2026-12-25 | 1.8 | In the script "a part not checking" nobody knows what the voice note says, so later decisions do not use it. In the golden set the note is heard | Rule R10 |
| 2026-12-25 | 1.8 | After a break an item can arrive a second time, when the connection was lost before the `ack`. The app drops it by its `item_id` | This is how the real queue works too (5.4) |
| 2026-12-25 | 1.8 | The logo in the dev build opens a menu for the team: the gallery and the scripts. A script is shown line by line until the screens of phase 2 exist | The texts of this menu are not in `docs/COPY.md`, because no user sees them |
| 2026-12-25 | 2.1 | On the iPhone, where only email is offered, "Use email" is the white button | A page needs one main button. Approved on 2026-12-25 |
| 2026-12-25 | 2.1 | New text "No connection. Try again." when the sign-in fails without a connection | The approved offline text says that messages wait, and here there are none. Approved on 2026-12-25 |
| 2026-12-25 | 2.1 | Until the pages of 2.3 and 2.12 exist, both buttons of Welcome sign in at the fake back end and show the script line by line | No button leads nowhere |
| 2026-12-25 | 2.2 | All screens read from one store, `app/lib/data/local/store.dart`. It holds the rules of Appendix C once: repeated items, order, late decisions, sending again. It lives in the memory until the encrypted database comes under it (5.2) | The same tested code works with the fake and with the real back end |
| 2026-12-25 | 2.2 | The dot on Shield is for WARN and HELP NOW. A caution gets a row in "Recent", but no dot | A caution is "a quiet note" in the design |
| 2026-12-25 | 2.2 | A closed warning card opens again when the level rises, when the request is another one, or when the rules ask for a sound. The level itself never goes down by closing | The plan says when a card closes, not when it comes back. Approved on 2026-12-25 |
| 2026-12-25 | 2.2 | My message says "Not sent. Try again" when the server refuses it, or when no answer comes for 30 seconds with a connection. Without a connection it waits and says "Sending" | "Messages wait here" is the approved offline text |
| 2026-12-25 | 2.2 | Buttons whose page comes later open a page for the team that names the task: New chat and New call (2.14), Your profile (2.16) | No button leads nowhere, and nobody takes it for a finished page. None may be left after 2.22 |
| 2026-12-25 | 2.2 | The line-by-line view of the scripts is gone: the dev menu now starts a script and opens Chats | The real screens show it from here on |
| 2026-12-25 | 2.3 | "Flagged" shows chats at WARN or HELP NOW, the same ones that carry the "!" mark | The mark and the filter must mean the same. Approved on 2026-12-25 |
| 2026-12-25 | 2.3 | The search looks at names and at the words of all messages on the phone, and shows the message it found. Arabic letters that people write in two ways count as the same | It stays on the phone; nothing is sent |
| 2026-12-25 | 2.3 | New texts: "Nothing found.", the names of days and months, AM and PM (E.6), "{n} unread" (E.7, read aloud) | No approved picture shows them. Approved on 2026-12-25 |
| 2026-12-25 | 2.4 | A playing voice note only runs its time; it makes no sound yet. The sound comes with 5.6, where the real notes come | The notes of the fake back end are silent |
| 2026-12-25 | 2.4 | All voice notes show the bars of the approved picture, not their own loudness, until 5.6 | The phone cannot know the loudness before it has the sound |
| 2026-12-25 | 2.4 | "typing" in an open chat is a small bubble with the three dots at the end, not a line under the name | The line under the name says "Not verified", and that must not disappear. Approved on 2026-12-25 |
| 2026-12-25 | 2.4 | The picture has no **+** in the app, so the text field is wider than in the picture | Plan, section 5: no photos and files in version 1 |
| 2026-12-25 | 2.4 | Pages keep their distance from the edge of the phone itself (camera, gesture line, the three buttons of Android) instead of the fixed 47 of the pictures | The pictures show one iPhone; other phones have other edges |
| 2026-12-25 | 2.4 | New text "OK" beside "No connection. Try again.", when a voice note cannot be fetched | The message must be closable. Approved on 2026-12-25 |
| 2026-12-25 | 2.5 | At HELP NOW the chat shows the orange pill, "You shared your code / Show", and it opens Help now. It cannot be hidden | The pictures show no chat at this level, and the steps must stay one tap away. Approved on 2026-12-25 |
| 2026-12-25 | 2.5 | A closed card opens again when the level rises, when a new request at WARN appears, or when the rules ask for a sound. This replaces the row of 2.2 | That is the rule of `docs/reference/PHONE_API_poc.md`, section 3 |
| 2026-12-25 | 2.5 | The same caution is shown once, not under every message | The server sends it again with every message while it lasts |
| 2026-12-25 | 2.5 | With large text and an open keyboard the warning card scrolls inside the place that is left | Otherwise its buttons would be outside a small screen |
| 2026-12-25 | 2.5 | New text: "The site is 1 day old." | "1 days old" is wrong English. Approved on 2026-12-25 |
| 2026-12-25 | 2.6 | A code is also found in Arabic and Persian digits, and with spaces or dashes between the digits | Rule R10 speaks of digits; phones in Egypt write both kinds |
| 2026-12-25 | 2.6 | "Undo" stands for 6 seconds, then "You blocked {name}. / Unblock" | Rule R8 names the second state, the picture shows the first. No time was given. Approved on 2026-12-25 |
| 2026-12-25 | 2.6 | After a block the warning card and its pill are not shown, but the marks, the yellow pills and Help now stay. After "Unblock" the warning is back | The picture shows no card, and rule R8 keeps the warnings |
| 2026-12-25 | 2.6 | The call button of a blocked person is grey and does nothing | A call to somebody who is blocked makes no sense. The picture shows it white. Approved on 2026-12-25 |
| 2026-12-25 | 2.6 | A block shows at once. If the server cannot be reached it is taken back and the chat says "No connection. Try again." | The app must not say "blocked" when the person can still write |
| 2026-12-25 | 2.7 | A tap anywhere on a row calls the person, not only on the round button | Plan 2.7: "tap a person to call" |
| 2026-12-25 | 2.7 | New texts for calls without a talk: "Declined, {time}", "Busy, {time}", "No answer, {time}" | The picture has only "Missed" and calls with a length. Approved on 2026-12-25 |
| 2026-12-25 | 2.7 | "Missed" is every call to me that was never answered, also when the caller stopped first. A call I declined is not missed | "Missed" should mean that I did not know about it |
| 2026-12-25 | 2.8 | The bar back to a call stands under the top of every chat and on Chats, Calls and Shield, not only in the chat of that call. New text: "Back to the call" | Otherwise a call could not be reached any more after leaving the chat. There is no picture of the bar. Approved on 2026-12-25 |
| 2026-12-25 | 2.8 | "Protected" needs three things at once: the server says that this call is checked, the part Calls is "On" and not "Basic checks", and there is a connection to the server | Rule R10. Without the connection nobody can say that it is still checked |
| 2026-12-25 | 2.8 | A call page shows its end for 2 seconds and then leaves by itself | Without it, "Busy" or "No answer" could not be read |
| 2026-12-25 | 2.8 | A call that ends on this phone without a connection is ended on the server as soon as there is one | Rule R2: a call always gets an end |
| 2026-12-25 | 2.9 | When a warning comes while I am on another page, the call page opens by itself. In the chat of that call it does not: the chat shows its own card | Rule R4 asks for the card when the app is on the screen. Approved on 2026-12-25 |
| 2026-12-25 | 2.9 | After "I shared it" the call page opens Help now, and the card says "Hang up" once more; closed, its bar opens Help now | As long as the call runs, hanging up is the most important step |
| 2026-12-25 | 2.9 | The bar back to a call is orange after a warning in it | The same colour as every warning. Approved on 2026-12-25 |
| 2026-12-25 | 2.9 | When a call is no longer checked after a warning, it says "Not checked", not "Flagged". The embers and the card stay | Rule R10: the moving bars beside "Flagged" say that EDRAK still listens |
| 2026-12-25 | 2.10 | The ticks and the number of the bank are kept in the encrypted storage of the phone, not in the plain settings | Plain settings go into the backup of an Android phone. Both must stay on this phone |
| 2026-12-25 | 2.10 | A tick holds for 48 hours and belongs to one thing: "Call your bank" about the PIN is not ticked for the card | After a new mistake no step may look done |
| 2026-12-25 | 2.10 | How long Help now can be opened again comes from the server, which ends HELP NOW after 48 hours (L5). The phone does not count | One clock. If both counted, the warning and the page could disagree |
| 2026-12-25 | 2.10 | "I shared it" opens the page at once, before the server has answered, also without a connection | These steps cannot wait |
| 2026-12-25 | 2.10 | On a device that cannot call, "Call" also says "Use the number on your card" | There is no approved text for it, and this one helps |
| 2026-12-25 | 2.11 | When something is not checked, the tick on the card becomes "!", and each part says "On", "Basic checks" or "Not checked". With everything on, the card is that of the picture | There is no picture of these states. Approved on 2026-12-25 |
| 2026-12-25 | 2.11 | "Basic checks" on all three parts gives "Protection is off" | Rule R10 counts only real models. Approved on 2026-12-25 |
| 2026-12-25 | 2.11 | "No warnings. Good." stands there only while protection is on | "Good." would be too much while something is not checked |
| 2026-12-25 | 2.11 | A row opens the chat with its card open again; "You shared your code" opens Help now while the server keeps it at HELP NOW | The details sheet comes with 2.18 |
| 2026-12-25 | 2.11 | The dot goes only when Shield can really be seen, not while another page lies over it or the app is in the background | Rule R10: a warning that was not seen yet |
| 2026-12-25 | 2.11 | "Recent" shows the same warning of the same chat once a day | On the emulator the list filled up: the server's first reason went back and forth between the code and the card |
| 2026-12-25 | 2.12 | The privacy text is a draft from Appendix C, the list of outside services and the table of section 7. The word "Draft" stands above it | The final text comes from the privacy owner before task 10.2. Approved on 2026-12-25 |
| 2026-12-25 | 2.12 | Two ticks before "I agree": the age, and "EDRAK may check my messages, voice notes and calls" | Rule R3 and Apple's rule 2.5.14 ask for a clear yes to the checking. Approved on 2026-12-25 |
| 2026-12-25 | 2.12 | After every sign-in the app asks for the profile, and opens the consent or the name if one is missing | The app may have been closed in the middle of joining |
| 2026-12-25 | 2.12 | The app counts the wrong codes itself for "{n} tries left" | The answer `code_wrong` does not carry the number. The server decides |
| 2026-12-25 | 2.12 | The code field turns Arabic digits into 0 to 9, and the sixth digit sends the code | Arabic keyboards write ٠ to ٩, and the server takes only 0 to 9 |
| 2026-12-25 | 2.13 | The page comes once on every phone after the sign-in, and again from "My profile" | Permissions belong to the phone, not to the account |
| 2026-12-25 | 2.13 | "Test ring" is a call notification with the phone's own ringtone for 10 seconds. The ringing over a locked screen comes with 7.4 and has its own channel | Android never lets an app change the sound of a channel. Approved on 2026-12-25 |
| 2026-12-25 | 2.13 | `MainActivity.kt` answers three small questions: the maker, whether full-screen calls are allowed, and the page of the settings for it | No installed package tells them |
| 2026-12-25 | 2.13 | The help names the menus of Samsung, Xiaomi, Oppo, Realme, Vivo and Infinix as they are generally known | The names differ between versions. Task 7.4 checks them on real phones. Approved on 2026-12-25 |
| 2026-12-25 | 2.14 | The field "Save as" is empty and does not suggest the name that the person gave themself | A saved name is one the user trusts, and EDRAK's checks build on it. Approved on 2026-12-25 |
| 2026-12-25 | 2.14 | The searched email is kept only in the memory of the page and never in a page address | An address of a page can end up in a log |
| 2026-12-25 | 2.14 | Blocked people stay in "New chat" with "You blocked {name}." and are missing in "New call" | The chat is the place to unblock, and a call is not possible |
| 2026-12-25 | 2.15 | A saved person whose own name is another one shows "Their own name: {name}" | Somebody can take the name of a bank later. Approved on 2026-12-25 |
| 2026-12-25 | 2.15 | The official sites are plain text and cannot be opened | EDRAK never opens a link by itself, and the way to a site is the link sheet of 2.18 |
| 2026-12-25 | 2.16 | Signing out deletes the chats, the bank's number and the ticks of Help now from this phone, and the sheet says so first | The next person who signs in on this phone must not find them. The server no longer has the messages. Approved on 2026-12-25 |
| 2026-12-25 | 2.16 | Signing out also works without a connection, deleting the account does not | Leaving a phone must always be possible. A deletion that the server does not know would be a false promise |
| 2026-12-25 | 2.16 | "About" has its own list of licences, not Flutter's page | Flutter's page brings its own look and texts |
| 2026-12-25 | 2.17 | The notice is part of the call page, not a sheet over it | It belongs to the call: a swipe cannot close it by accident, and the person who calls stays in sight. Approved on 2026-12-25 |
| 2026-12-25 | 2.17 | Without a speech model the notice has the button "Continue" and beside it the red button of every call page | The plan gives this case one button. Without the red one a person who picked up could not hang up there. Approved on 2026-12-25 |
| 2026-12-25 | 2.17 | Before my own call is accepted, back and the arrow mean no, and nothing was sent. If somebody calls in that moment, their call shows | The server and the other person know nothing of my call yet |
| 2026-12-25 | 2.17 | The text of the notice also comes back for five seconds when the speech model starts during a call | The person was told that this call is not checked. From then on it is |
| 2026-12-25 | 2.17 | The scripts of the fake back end no longer answer calls by themselves; a call nobody answers ends as missed after 45 seconds | There are buttons now |
| 2026-12-25 | 2.18 | On the warning pill a tap on the text opens the details, and "Show" shows the card or Help now | The plan wants the details from the pill, the design wants "Show". Nothing changes in the look |
| 2026-12-25 | 2.18 | "Not a scam" closes the card like the cross. The level of the chat stays until the server says something else | The phone never lowers a level itself, and the plan keeps feedback apart from the rules (6.10) |
| 2026-12-25 | 2.18 | "Thanks. Saved." shows only when the server has saved it. Without a connection the sheet says so | A text must not claim what did not happen |
| 2026-12-25 | 2.18 | Until the server has answered, the phone finds links itself, only to say "Not checked yet". Links in messages are underlined | A link that cannot be tapped would be copied by hand into a browser. Approved on 2026-12-25 |
| 2026-12-25 | 2.18 | "Copies {site}" shows only when the chat has one risky site | The reason of a decision names the copied site but not the link it means |
| 2026-12-25 | 2.18 | "Open" is white only when no risk was found | At "New or hidden site" and "Not checked yet" opening is not the thing to do. Approved on 2026-12-25 |
| 2026-12-25 | 2.19 | A tap starts the recording, another one stops it. Nobody has to hold the button | Holding for up to five minutes is hard, and a slip would send or lose the note. Approved on 2026-12-25 |
| 2026-12-25 | 2.19 | After 5 minutes, when a call starts, or when the app goes to the background, the recording stops and stays until it is sent or cancelled. Leaving the chat or blocking the person forgets it | Nothing is sent without a tap, and nobody is recorded by a page they do not see |
| 2026-12-25 | 2.19 | A note shorter than one second cannot be sent | That is a tap by accident |
| 2026-12-25 | 2.19 | `crypto` 3.0.8 is now named in `pubspec.yaml` | The protocol wants the SHA-256 of a note. The package was here already, through others |
| 2026-12-25 | 2.19 | One new icon, a square for "Stop" | The approved icons have none |
| 2026-12-25 | 2.20 | From the menu of a chat and from Shield the person also chooses the message, among the newest 20 of the other person. New texts: "Which chat?", "Which message?", "No messages to report." | The protocol reports one message, not a chat. Approved on 2026-12-25 |
| 2026-12-25 | 2.20 | The menu of a message has "Copy" too, and my own messages only have "Copy". The menu of a chat also has "Block" | A menu with one line looks broken, and my own words are not a scam against me. Approved on 2026-12-25 |
| 2026-12-25 | 2.20 | The placeholder page `LaterScreen` is deleted | Every page it stood for exists now |
| 2026-12-25 | 2.21 | The payment and the code are on one page, each with its own button. Digits only, at most 8. New texts: "This is only a test. No money moves, and nothing you type is kept.", "Amount", "Pay", "Test code" | Rule Q5 gives the plus one job. Eight digits are too short for a real card, if somebody types one by mistake. Approved on 2026-12-25 |
| 2026-12-25 | 2.22 | "You signed in on another phone" has a second line: "Not you? Sign in here again. That signs the other phone out." | Somebody who gave a code away sees exactly this page, and signing in again helps at once. Approved on 2026-12-25 |
| 2026-12-25 | 2.22 | A page more than the plan names: "Please sign in again", for `expired` | The protocol has this reason, and going to the first page without a word looks like a mistake. Approved on 2026-12-25 |
| 2026-12-25 | 2.22 | After `deleted` and `other_phone` everything of the account leaves this phone. After `suspended` and `expired` the number of the bank and the ticks of Help now stay. Task 5.2 must do the same with the chats, and delete them when another account signs in | A suspension can be a mistake, and after an expired session the same person comes back |
| 2026-12-25 | 2.22 | An app whose version or whose server settings are unknown is not too old | A mistake here would shut out everybody |
| 2026-12-25 | 2.22 | The letters of an avatar skip brackets and other signs: "Nour (sister)" is NS | It showed "N(". Seen on the emulator |
| 2026-12-25 | 3.1 | A list that has not come shows grey rows that stand still. A button whose request runs shows the three dots of "typing" in the place of its text. Both only after 0.3 seconds | No approved picture shows a wait. These are the shapes and greys that the app has already. To be approved at the stop after 3.9 |
| 2026-12-25 | 3.1 | New texts: "This takes longer than usual." after 8 seconds, and "Loading" for the screen reader | A list that does not come needs a word. To be approved at the stop after 3.9 |
| 2026-12-25 | 3.1 | Shield says "Protection is off" until the server has answered, also in the first moment | Rule R10: nothing is checked before that |
| 2026-12-25 | 3.2 | A person whose name is empty, or holds only signs that nobody sees, is called "No name", with "?" in the circle | An account has no name until its name page is done, and an empty name in a call looks like a fault. To be approved at the stop after 3.9 |
| 2026-12-25 | 3.2 | Signs that turn the direction of a text are taken out of names before they are shown. Messages stay as they are | With them "knaB" can be made to look like "Bank". The server should do the same in task 4.7 |
| 2026-12-25 | 3.2 | A page title has at most three lines and a button two. A longer name ends in dots | "Block" and "Report" must stay in reach |
| 2026-12-25 | 3.3 | Buttons of a call that take the place of others wait 0.6 seconds before they take a tap | "Answer", "Accept" and "End call" are in one place. A double tap on "Answer" accepted the notice unread, which rule R3 does not allow, and a third tap hung up |
| 2026-12-25 | 3.3 | New texts, only read aloud: "You" before my own message, "EDRAK marked words in this message." before a marked one | Seen people tell them by side and colour. To be approved at the stop after 3.9 |
| 2026-12-25 | 3.3 | Warnings are read as live regions, not as announcements | Android gave up announcements, and a live region was read at once in the round with TalkBack |
| 2026-12-25 | 3.4 | The card of a call stays until the call ends, also when a later decision is weaker. What is new is judged by the last decision of the chat, as in the chat itself | The person on the line has not changed. A card that goes away while they talk would look like "all is well" |
| 2026-12-25 | 3.5 | A late frame is a refresh of the screen that gets no new picture while something moves. Build and drawing times are printed too, but do not decide | The drawing time contains the waiting for the screen on some devices: on the emulator a third of the frames looked late although every refresh had its picture |
| 2026-12-25 | 3.5 | Seven approved pictures were drawn again: four pixels differ in each, at the two ends of the line under a marked word | The newest decision was counted twice, so its line was painted twice on itself. Now it is painted once. Nobody can see the difference |
| 2026-12-25 | 3.9 | Phase 4 starts before the app is approved on real phones. 3.5 to 3.9 stay open | The phones are not there yet, and the server does not need them. Ahmed said yes on 2026-12-25 |
| 2026-12-25 | 4.1 | Logs are not filtered. Only known fields with a fixed shape can be written, and the texts of other packages and of errors never are. An error shows its kind and where it happened | A filter always forgets something. A database error holds the values of the query |
| 2026-12-25 | 4.1 | The address of a phone is used for the request limit in memory and is never logged. The limit is wide (600 a minute, 100 at once) | It is personal data, and a whole room of testers can share one address. Behind Caddy the real address has to be passed on (task 5.8) |
| 2026-12-25 | 4.2 | `patterns` and `memory_entries` have no table yet | They belong to the learning loop (TO BE DONE, AI), and their columns are not decided. A later migration adds them |
| 2026-12-25 | 4.2 | The key of a phone is the account together with the phone's id, not the id alone | The phone makes its id itself. With the id alone, somebody could take over the row of another person's phone |
| 2026-12-25 | 4.2 | Nothing is deleted automatically together with an account | Rule R9 names the order. A table that was forgotten shows as an error, and does not stay behind or vanish unseen |
| 2026-12-25 | 4.3 | An address gets at most 5 codes an hour and 15 a day. After that: "Too many tries. Wait {n} minutes." | R1 limits the tries of one code. Without a limit on the codes somebody could ask for new ones and go on guessing. With it they have 75 guesses a day at a million codes |
| 2026-12-25 | 4.3 | An account that is suspended or being deleted answers `suspended` or `deleted`, after the right code | The contract names no code for it. The app shows "Something went wrong. Try again." for both today. Only the owner of the address can see it |
| 2026-12-25 | 4.3 | An address may hold only plain letters, digits and the usual signs | A look-alike letter from another alphabet would be another person with the same looking address |
| 2026-12-25 | 4.3 | The text of the email with the code is new in COPY.md | The plan has none. To be approved at the next stop |
| 2026-12-25 | 4.3 | The pilot does not start with the keys of a laptop, with keys under 32 characters, or with emails that travel without encryption | A forgotten setting must stop the server and not weaken it |
| 2026-12-25 | 4.4 | The next refresh token is calculated from the old one with the server's key | When an answer was lost, the phone gets exactly the same answer again for 60 seconds, and nothing readable has to be saved for it |
| 2026-12-25 | 4.4 | The server asks the database at every request whether the phone is still signed in | A phone that was signed out is out at once and not after 15 minutes |
| 2026-12-25 | 4.4 | A 401 answer names the reason: `other_phone`, `suspended`, `deleted` or `expired`, and `signed_out` for an access token that ended | The same four words as `signed_out` on the live connection, so the app shows the same pages |
| 2026-12-25 | 4.5 | The address decides which account it is. Google's own number of the person only helps when they change the address at Google | Rule R1: the same verified email is the same account. People are found by their address |
| 2026-12-25 | 4.5 | Name and picture of the Google account are not read | EDRAK does not need them, and what is not taken cannot be lost |
| 2026-12-25 | 4.5 | Without the Google id the welcome page shows only "Use email", as on the iPhone | A button that cannot work would only disappoint. Nothing in the look is new |
| 2026-12-25 | 4.6 | Before the consent, the age and the name are there, the server answers `join_first` to everything that touches other people | The app asks for them in this order. The server must not depend on the app for it |
| 2026-12-25 | 4.6 | Names are saved without the invisible signs that turn writing around, and a name that nobody can see is refused | Such a name could look like another one, for example like a bank |
| 2026-12-25 | 4.6 | `DELETE /me` does step 1 of rule R9 now. The rows stay until the job of phase 8 exists | Nobody can use such an account in between. Before the pilot starts, the job must be there |
| 2026-12-25 | 4.7 | Whoever is blocked can no longer find the person who blocked them. If they know each other already, nothing changes for them | Rule R8: the block must stay unknown. The answer is the same as for an address without an account |
| 2026-12-25 | 4.7 | 30 searches an hour for each account, then "Too many tries. Wait {n} minutes." | Enough to add a whole family. It is too slow to go through a list of addresses. Task 8.4 tunes it |
| 2026-12-25 | 4.7 | Opening a chat does not show it to the other person. It appears there with the first message | Otherwise somebody could put their name into the list of a stranger without writing anything |
| 2026-12-25 | 4.7 | A block that names a warning is remembered as feedback only when this person got that warning about that chat | Otherwise a phone could write feedback about other people's warnings |
| 2026-12-25 | 4.8 | The commands ask for the email and refuse one that is typed into the command | The terminal saves every command in a file, and an email must not stand there |
| 2026-12-25 | 4.8 | An official site must be a name that a company can own: `bank.com.eg`, not `www.bank.com.eg`, `com.eg` or `github.io` | With a shared ending as "official", every scam page under it would look real |
| 2026-12-25 | 4.8 | `show`, `unverify` and `restore` exist too | The plan names four commands. A mistake must be possible to take back |
| 2026-12-25 | 4.9 | Before task 5.1 a phone learns that it was signed out at its next request or when the app opens | There is no live connection yet over which the server could say it at once |
| 2026-12-25 | 4.9 | `/config` says "off" for chats, links, voice notes and calls | Rule R10: nothing checks yet. Phases 6 and 7 switch the parts on |
| 2026-12-25 | 4.9 | On the phone only the refresh token is kept, in its encrypted store. The access token stays in the memory | A copy of the phone's data holds nothing that works |
| 2026-12-25 | 4.9 | Somebody whose account is suspended or deleted sees that page also when they sign in | The pages and texts exist since 2.22. "Something went wrong" would be wrong here |
| 2026-12-25 | 5.1 | The server asks the database at every ping whether the sign-in still holds | The commands of the team are another program. So a suspended phone hears it within 25 seconds without a channel between the two |
| 2026-12-25 | 5.1 | More than 600 messages a minute wait instead of being refused | A phone that was offline sends everything it kept. Nothing may get lost |
| 2026-12-25 | 5.1 | On the public server (5.8) uvicorn gets `--ws-max-size 65536` | The server closes a connection after a message of more than 64 KB, but uvicorn alone would first take in 16 MB |
| 2026-12-25 | 5.1 | "Online" now means that the live connection is ready, not that a request worked | Messages and warnings come only over it |
| 2026-12-25 | 5.2 | `ack` goes out only after the item is in the file, already now | The store and the file come together here, and without it a killed app would lose what the server has deleted. Task 5.4 tests it with the real queue |
| 2026-12-25 | 5.2 | When the encrypted store of the phone cannot be read, nothing is erased and no new key is made: the app waits and tries again | The package's own setting would delete every key on an error, and with it all chats, without a word |
| 2026-12-25 | 5.2 | A file that is damaged, or whose key is gone, is replaced by an empty one | It cannot be read any more by anybody, and the app must go on |
| 2026-12-25 | 5.2 | The first run after a new install is known by the missing folder of the chats. Then every key of the app is cleared | An iPhone keeps the keys when the app is taken off, but not the folder |
| 2026-12-25 | 5.2 | When the sign-in ran out or the account is suspended, the chats stay on the phone, for the same account only. Signing out, deleting the account, or another phone taking over erases the file and the key. Another account finds nothing | The same person comes back after the first two; after the others somebody else may hold the phone |
| 2026-12-25 | 5.2 | Android: the whole app is left out of backups and of the move to a new phone. iPhone: the folder with the chats is marked, and the key never leaves the phone | A copy in a cloud could not be opened, and must not exist |
| 2026-12-25 | 5.2 | A voice note that was not sent when the app was closed shows as not sent | Its sound is kept from task 5.6 on |
| 2026-12-25 | 5.3 | The encrypted queue row is written with the message, already now. Task 5.4 adds delivering, `ack` and the end after 30 days | "Accepted" must mean that the message is not lost |
| 2026-12-25 | 5.3 | The queue is encrypted with AES-256-GCM. Each row is bound to its item, its person and its kind, and names the key that closed it | A row that is copied to somebody else does not open. The new key every 30 days comes with 8.7 |
| 2026-12-25 | 5.3 | A message to somebody who is suspended is accepted and waits. To somebody who is being deleted it is `account_gone` | A suspension can be a mistake |
| 2026-12-25 | 5.3 | `slow_down` is not sent. More than 600 messages a minute wait in the connection (5.1) | Nothing may get lost |
| 2026-12-25 | 5.3 | A message with only spaces is `bad_request`. 4,000 letters are counted as Unicode code points, on the phone too before sending | The chat box counts what looks like one letter, and one emoji can be many. A message above 64 KB would end the connection, again after every new start |
| 2026-12-25 | 5.3 | From the first message on, both people are in each other's list, not saved. `first_message_at` is the same for both | The receiver must see the chat, and the engine must know how long they have written |
| 2026-12-25 | 5.3 | A connection that breaks within 10 seconds counts as a failure, so the next try waits longer, also when other requests get through | Found by a test: a message on which the server gives up made the app connect again without any pause |
| 2026-12-25 | 5.4 | Until the engine of phase 6 exists, a message counts as finished when it is stored (`Messages(checked=False)`). With the engine, `Queue.analysed` is called in the transaction of rule L6 | Otherwise every message would lie on the server for 30 days. Without a decision the phone shows "Not checked", so nothing looks clean |
| 2026-12-25 | 5.4 | At most 200 items are on their way to one phone. The next ones follow when it saved some | A phone that was away for weeks must not fill the memory of the server |
| 2026-12-25 | 5.4 | The server looks for items that are not on their way, and not for items after a position | Two chats can write at the same moment. Then the lower position can be stored later and would be skipped |
| 2026-12-25 | 5.4 | An item that was closed with another key stays until it expires. A damaged one is skipped and logged without its content | A wrong key in the settings must not delete messages, and one bad row must not hold up the rest |
| 2026-12-25 | 5.4 | The server takes away expired queue items every hour, already now | The 30 days are a promise of this task. Task 8.1 adds the other tables |
| 2026-12-25 | 5.4 | Rule R8 (blocking removes what waits) is done here | Task 4.7 had no queue yet |
| 2026-12-25 | 5.5 | "Delivered" is counted when the phone says that it saved a message, not when it was sent to it | The number must not promise more than is true |
| 2026-12-25 | 5.5 | The numbers never go back, on the server and in the app, and "read" is also "delivered" | Two messages of the server can overtake each other |
| 2026-12-25 | 5.5 | The app says "read" again after every break and every start | Nobody knows whether the last one arrived. A second time changes nothing |
| 2026-12-25 | 5.5 | Typing is stored nowhere, and does not pass when one of the two blocked the other | Whoever is blocked must not reach the other person in any way |
| 2026-12-25 | 5.5 | The page shows one tick for "sent" and two for "read", as approved in 2.4. "Delivered" is stored and sent, and not shown | The look is approved |
| 2026-12-25 | 5.5 | A message from the time of a block looks delivered to its sender when a later one arrives after the block has ended | "Up to" is one number. Telling the sender about the block would be worse (rule R8) |
| 2026-12-25 | 5.6 | A voice note is AAC in `.m4a`, one channel, 16 kHz, 32 kbit/s | That is what speech models listen to. Five minutes are about 1.3 MB, and the server takes 6 MB at most |
| 2026-12-25 | 5.6 | The phone fetches the sound as soon as the note comes, keeps it in the encrypted database, and only then says "received" | The server can delete it early, and it plays without a connection |
| 2026-12-25 | 5.6 | While it records and while it plays, the sound is a plain file in the private temporary folder of the app. It is deleted right after, and at every start | The phone's recorder and player work with files. No other app and no backup sees that folder |
| 2026-12-25 | 5.6 | The server reads the upload in memory only | The web framework writes everything over 1 MB as it is into a temporary file. A test forbids it |
| 2026-12-25 | 5.6 | The server takes only files that begin like `.m4a`, and only when the SHA-256 is right | A half upload must not reach the other phone |
| 2026-12-25 | 5.6 | An account can send 120 voice notes in an hour | A full disk would stop everybody |
| 2026-12-25 | 5.6 | The bars of a voice note stay the ones of the approved picture, for every note | The real loudness needs a decoder for the sound, which would be one more package. It can come later without a change of the protocol |
| 2026-12-25 | 5.6 | A note that cannot be played says "Something went wrong. Try again." when it is not the connection | "No connection" would be wrong. The text is an approved one |
| 2026-12-25 | 5.6 | With the fake back end, notes stay silent and nothing is recorded | The dev build must work without the microphone. The real sound is tried with the real server |
| 2026-12-25 | 5.6 | `audio_session` 0.2.4 is now named in `pubspec.yaml` | The app sets it to speech. The package was here already, through `just_audio` |
| 2026-12-25 | 5.7 | The app gives up its connection when it leaves the screen, after the answers to what it just sent (at most 10 seconds) | The server sends a push only to a phone that is not connected. An app in the background would take the message and nobody would hear of it. **Phase 7 must keep the connection during a call** |
| 2026-12-25 | 5.7 | After coming back, "No connection" shows only when 3 seconds were not enough | Otherwise it would flash, and be read aloud, at every return |
| 2026-12-25 | 5.7 | A connected phone that does not confirm a message within 10 seconds gets a push too | Its connection is probably dead, for example after it lost its network |
| 2026-12-25 | 5.7 | Several messages of one chat within 10 seconds are one push, and one line on the phone for each chat | One sound is enough, and the line is the same anyway |
| 2026-12-25 | 5.7 | Android phones register with Google's installation id, not with the older token | Both Firebase packages of Appendix D call the token outdated. The field `push_token` holds the id |
| 2026-12-25 | 5.7 | Google and Apple hear of a phone only after the sign-in. Signing out ends it; without a connection the next start of the app tries again | A phone where nobody is signed in must not get pushes |
| 2026-12-25 | 5.7 | The Firebase packages are still linked into the iPhone app, but never started there | A Flutter package cannot be left out for one platform. Its automatic parts are turned off in `Info.plist` |
| 2026-12-25 | 5.7 | Pushes wait in the memory of the server only. A push that fails three times is given up | The message itself is safe in the queue |
| 2026-12-25 | 5.7 | New text for approval at 5.10: "Messages", the name of this kind of notification in the settings of an Android phone | Android asks for a name |
| 2026-12-25 | 5.8 | Caddy is built with the extra part `caddy-l4` 0.1.3 | LiveKit always tells the phones that its relay with TLS is on port 443, and the server needs that port too. Caddy looks at the name that is asked for and sends each to its place. Without it, calls fail in networks that let only port 443 through |
| 2026-12-25 | 5.8 | LiveKit and Caddy use the network of the machine itself, not one of Docker | LiveKit has to know its real address, and Caddy the real address of a phone for the request limits |
| 2026-12-25 | 5.8 | The server runs as one process | Who is connected is known only in its memory. For 30 to 50 people one is enough; task 10.5 measures it |
| 2026-12-25 | 5.8 | The server takes the address of a phone from Caddy. It can be reached only from the machine itself | Otherwise all phones would share one request limit |
| 2026-12-25 | 5.8 | LiveKit writes only warnings | Below that it writes the addresses of the phones |
| 2026-12-25 | 5.9 | The fake back end stays in the code, and the compiler leaves it out of the pilot build, because the setting is fixed when it is built | Tests and the dev build need it. Whether it is really out is not believed but looked up in the finished app |
| 2026-12-25 | 5.9 | The check also fails while `pilot.json` has no address of the server | Such an app could not sign anybody in |
| 2026-12-25 | 6.1 | Phase 6 was started before the stop of 5.10 was approved | Ahmed asked for it. 5.10 waits for two phones and stays open |
| 2026-12-25 | 6.1 | A value that may or may not be secret becomes PROVISIONAL: "order ID 12345678", a promotion code, a number of 11 or more digits, one unknown word after "what is your password?" | Rule P21 gives HELP NOW for any code, PIN, password, card or ID that the protected person writes while a warning is open. A wrong guess would be a false alarm of 48 hours. PROVISIONAL hides the value and starts nothing |
| 2026-12-25 | 6.1 | The expiry date of a card is hidden too, so G22 has one mask more than in the reference | The plan asks for it. No level changes |
| 2026-12-25 | 6.1 | A message with an Arabic word for code, PIN, password or card gets the strict masking, also when most of it is English | The English rules do not know these words. The real Arabic rules are still to be made (design A4) |
| 2026-12-25 | 6.2 | A site name without `https://`, `www.` or a path is a link only with a clear ending such as `.com` or `.shop` | "call.me" or "do it.so" is a missing space. The words of a message must not go out as a question about a site (6.8) |
| 2026-12-25 | 6.2 | A protected name of 3 or 4 letters also counts as a word of its own: `cib-verify.com`. A name of 1 or 2 letters only as the whole name | The plan asks for an exact match for short names. This keeps it and still catches the most common trick |
| 2026-12-25 | 6.2 | 15 more free page builders and 7 more short-address services than in the rule pack | Anybody gets a page there in a minute. They give a yellow warning, or a red one together with a protected name |
| 2026-12-25 | 6.3 | `card_id` is the id of the message, a colon, and the id of the person who sees the card | The contract wants the viewer in it. It is the same again after a crash, so nothing is written twice |
| 2026-12-25 | 6.3 | A number inside a link that is only perhaps private is not listed among the masks of the card | The whole link is hidden anyway, and the reference does the same. Codes and tokens in a link that are certain are still listed |
| 2026-12-25 | 6.3 | A display name also claims a company when it is written with look-alike letters or digits, such as "H0rizon Bank" | Otherwise one changed letter switches the check off |
| 2026-12-25 | 6.4 | The id of a release is made from the names and versions of its parts. A server with other parts makes a new release when it starts | Nobody can forget to name a new one, and going back to old parts gives the old id. Task 9.4 replaces it with folders |
| 2026-12-25 | 6.4 | A text model now also has a `version`, and the stand-in gives no ids of its own any more | Two versions of a model are two releases. The ids of the stand-in began again at 0 for each version of a card, which the tracker takes for a conflict |
| 2026-12-25 | 6.5 | The worker always takes the oldest unchecked event of a chat from the database and reads its text from the queue | One way for new messages, for a restart and after an error. No text waits anywhere else |
| 2026-12-25 | 6.5 | For a message that is dropped by a block, the engine runs only for the sender and without the text | The sender gets what any message of their own gives, also with an older warning in the chat. The person who blocked has no trace of it |
| 2026-12-25 | 6.5 | A voice note that nobody has heard is `checked: false` for the receiver, although the rules say `true` | The rules take a card without words for silence. Rule R10 |
| 2026-12-25 | 6.5 | New setting `EDRAK_CHECKING` (`on` or `off`), on by default | The tests of the transport run without the engine. When it is off, the phones say so (R10) |
| 2026-12-25 | 6.6 | The server looks every 30 seconds whether something has ended | The shortest time in the rules is 48 hours |
| 2026-12-25 | 6.6 | When HELP NOW ends after 48 hours and the request for the code is still open, the chat goes back to WARN and not to SAFE | That is what the rules say: a typed code does not close the request. It ends 14 days after it was last asked |
| 2026-12-25 | 6.6 | A decision by time starts no new hint, for example "uses the name of a saved contact" | Time only ends things |
| 2026-12-25 | 6.7 | The messages behind a voice note in the same chat wait until it is heard, 25 seconds at most | One after the other (R7). Otherwise "send me the code" in a note would come after the code itself. The messages are delivered at once in any case. If the pilot shows that the wait is too long, a note can be handled as a late fact |
| 2026-12-25 | 6.7 | When the listener misses one part of a note, the whole note is "Not checked" | Half a check must not look like a full one (R10) |
| 2026-12-25 | 6.7 | New secret `EDRAK_LISTENER_KEY`: the listener shows it when it connects | The pilot does not start without its own key |
| 2026-12-25 | 6.8 | A late fact that changes neither the risk nor a sentence on the phone is not saved and not sent | Most sites are old. Otherwise every link would give a second decision |
| 2026-12-25 | 6.8 | Safe Browsing version 5 with the search for hashes, instead of a local list | Only the first 4 bytes of a hash go out, also without the "?" part of the address. The local list would be 100 MB or more to keep up to date. It can come later behind the same class |
| 2026-12-25 | 6.8 | After a restart only the age of a site is asked again, not the list of Google | The address of the link is not stored, so its hashes are gone |
| 2026-12-25 | 6.8 | Open for the team: whether to use Safe Browsing at all. It needs a Google key, it is free only without a profit, and Google asks for its name next to such a warning | The consent text must name it (plan, section 4) |
| 2026-12-25 | 6.9 | A word is marked only while its request is part of the warning, one place for each request. A request without a clear word gets no mark. "Never share your code" is not marked | The pictures mark the words of the request, and a friend's harmless question stays plain |
| 2026-12-25 | 6.10 | Correction of 6.6: the empty event of rule L5 has its own card id for the rules, and only the decision is saved under the last card | With the id of the last card the rules forgot the links of that card. The comparison with the sample chats showed it |
| 2026-12-25 | 6.10 | Feedback about a decision that is not in the database is refused with `bad_request` | The ids come from the phone, and nothing but our own ids may be stored |
| 2026-12-25 | 6.11 | Only trouble of the database is tried again. Anything else in the engine gives a decision with `checked: false` at once | One message that breaks the engine must not stop its chat for ever, and rule R10 says it openly |
| 2026-12-25 | 6.11 | The level of such a decision is the last one, without a sound. A saved state that cannot be read is kept as it is | A warning must not go away because something broke, and a later version may read it |
| 2026-12-25 | 6.11 | A model gets 20 seconds. Then it counts as broken | A chat waits for its check, and the phone says "Not checked" after 10 seconds anyway |
| 2026-12-25 | 6.11 | When "I already did it" cannot be computed, it is saved, and the phone shows the steps of Help now, which it holds itself | Somebody who shared a code needs the steps at once |
| 2026-12-25 | 6.12 | What the phones show follows what really runs (rule R10): chats and links are "basic" while the stand-ins check them, voice notes only while a listener is connected, calls "off". After three messages in a row that broke the engine, all parts are "off" until one works again. Connected phones hear of every change | One message can be the reason itself, three mean that nothing is checked |
| 2026-12-25 | 6.12 | So Shield says "Protection is off" with "Basic checks" beside chats until the real models are there | Rule R10: a stand-in never counts as protection |
| 2026-12-25 | 6.12 | The push "Check this chat before you reply" goes out when a decision at WARN or HELP NOW has a sound. It takes the place of "New message" for this chat, and it stays the line of that chat until the person opens the app | Otherwise the other person could wipe the warning off the lock screen with a "hello" |
| 2026-12-25 | 6.12 | The sound of a warning is the phone's own sound for notifications, with its volume and its silent mode. No sound while a voice note is recorded or in a call, only the vibration | The other person would hear that there was a warning. The tone inside a call comes with rule R4 |
| 2026-12-25 | 6.12 | When a chat opens, the app asks for its newest decision | Decisions wait for a phone only for a while, and a new phone starts without them |
| 2026-12-25 | 6.12 | Correction: the app held back all feedback, a stop left from phase 5. A test now says that everything the phone sends goes out | The test on the emulator showed it: "I shared it" did not reach the server |
| 2026-12-25 | 6.12 | Phase 6 is approved, and phase 7 starts. 3.5 to 3.9 and 5.10 stay open | Ahmed said yes on 2026-12-25, on pictures from the emulator. The real phones are not there yet |
| 2026-12-25 | 7.1 | Only the server opens a room, and LiveKit opens none by itself (`auto_create: false`) | Otherwise an old token would open the room of a finished call again |
| 2026-12-25 | 7.1 | LiveKit names no outside server to the phones (`stun_servers` in `infra/livekit/dev.yaml`; on the public machine our own relay does it) | By default it sends each phone to servers of Google and Twilio, which would then see the address of every caller |
| 2026-12-25 | 7.1 | On a laptop the phones get the address of LiveKit from the name under which they reach the server. On the public machine it is a setting | An emulator, a phone on the Wi-Fi and a test on the laptop all use different names for the same machine |
| 2026-12-25 | 7.1 | The name of the LiveKit key on the public machine is always `edrak` | LiveKit asks for the same name in a file of the repository, so a free name would only be a way to make a mistake |
| 2026-12-25 | 7.2 | Limits that the plan does not name: 60 seconds to read the notice after answering, 30 seconds until both are in the room, 20 seconds to come back after the network was lost. Each ends as `failed` | A call must always get an end. 20 seconds without sound are long enough to know that it is over |
| 2026-12-25 | 7.2 | The messages of LiveKit only make the server look into the room. It also looks by itself every 5 seconds | A message can be lost, late or doubled. So nothing depends on their order |
| 2026-12-25 | 7.2 | After a restart of the server, a call in which both still talk goes on | LiveKit carries the sound without the server. Hanging up for them would be a fault of ours |
| 2026-12-25 | 7.2 | Who starts a call while an old one is still open: the old one ends. Two who call each other at the same moment: the second one gets `busy` | One phone is in one call. The app was closed in the middle, or it crashed |
| 2026-12-25 | 7.2 | Who blocked somebody cannot call them (403), and one account can start 60 calls in an hour, 10 at once | Calling again and again would be a way to wake a person at night |
| 2026-12-25 | 7.2 | A missed call has its own line on the lock screen of the phone and never takes the place of a warning | Otherwise a scammer could push the warning away by calling |
| 2026-12-25 | 7.3 | The phone asks for the microphone before it calls anybody, and before it says yes to a call. Without it the call ends, and the page says why | Otherwise the other person would answer and hear nothing |
| 2026-12-25 | 7.3 | The earpiece comes first in every call, also when the last one used the loudspeaker | Nothing private may come out of the loudspeaker for a moment |
| 2026-12-25 | 7.3 | The connection to the server stays open during a call, also when the app is not on the screen | The end of the call and, later, its warnings come that way |
| 2026-12-25 | 7.3 | An app that was closed in the middle of a call does not go back into it. The server ends the call after 20 seconds | The person closed it, and a microphone that opens by itself after a start would be a fright |
| 2026-12-26 | 7.4 | The call notification is Android's own (`CallStyle`), with Android's own words for "Answer", "Decline" and "Hang up" | The phone draws and translates them. Our page shows the texts of `docs/COPY.md` |
| 2026-12-26 | 7.4 | The phone keeps the names of the chats and the address of the server encrypted, outside of every backup, only for the ringing. They go with the sign-out | The push holds no name (rule R5), and a closed app has no time to open its database |
| 2026-12-26 | 7.4 | While it rings, the phone asks the server every 2 seconds, with the ring token, whether the call still rings | A push that says "it is over" can come late or never. So the ringing ends by itself, at the latest after 45 seconds |
| 2026-12-26 | 7.4 | Over the lock only the page of the call shows. A cover lies over the app until that page is there, and going on into the app asks for the PIN | Whoever holds the locked phone must not get to the chats |
| 2026-12-26 | 7.4 | If Android refuses the call service, the notification rings alone | A push that came late gives an app no time for a service. It must ring all the same |
| 2026-12-26 | 7.4 | Opening the app takes only the lines of messages away, not every line | The emulator showed that the app silenced its own ringing when it opened |
| 2026-12-26 | 7.5 | Calls of EDRAK do not go into the list of the Phone app | That list goes to the other devices of the person through iCloud |
| 2026-12-26 | 7.5 | Apple's call page says "(not in your contacts)" behind the name of somebody who is not saved | It has one line only, and a scammer can call themselves "Bank" |
| 2026-12-26 | 7.5 | The app makes its Flutter engine itself, at the start, instead of the storyboard | A push of a call starts the app without a page. The engine of the storyboard would only start when somebody opens the app |
| 2026-12-26 | 7.5 | Three functions of the call library are marked as experimental: they let Apple's call page own the sound | There is no other way in this library. Its version is fixed, and an update needs a test on an iPhone |
| 2026-12-26 | 7.6 | Until the team has recorded the two spoken notices, a voice of the iPhone reads the approved texts | It needs no file and no network, and says exactly what `docs/COPY.md` says |
| 2026-12-26 | 7.7 | Answering a normal phone call ends the call of EDRAK, on both kinds of phone | Android gives the microphone to the phone call. The other person would hear nothing and not know why. Apple's call page offers the same: "End and accept" |
| 2026-12-26 | 7.7 | The loudspeaker button wins over a headset. Without it a headset comes first, then the earpiece | Whoever presses it wants the loudspeaker |
| 2026-12-26 | 7.8 | The listener gets one more package: `av` 19.1.0 (81 MB) | A voice note is AAC, and a speech model needs plain sound. This one unpacks it in memory. The usual program for it works with files |
| 2026-12-26 | 7.8 | A call counts as checked only while the listener is in the room, hears both people and keeps up with them. More than 10 seconds of sound waiting is "not checked" | Rule R10. A warning that comes much too late is none |
| 2026-12-26 | 7.8 | The listener leaves every call when the server is away, and the server asks it in again every 5 seconds while it does not hear a call | Nobody is heard without the server, and a lost message heals by itself |
| 2026-12-26 | 7.8 | The listener refuses an address without TLS, except on its own computer | It sends what people said |
| 2026-12-26 | 7.8 | `calls.unchecked_s` counts the seconds of a call in which nobody checked. The time while the server itself was restarted is missing in it | Nobody was there to count |
| 2026-12-26 | 7.9 | Provisional words are tried on what is stored about the chat, and only the decision is kept when it raises the level. The final words start from the same place again | Rule L9 does not say what happens when the final words differ. This way nothing of a word that was heard wrongly stays. Evolving the state with every version would leave its request open for 48 hours |
| 2026-12-26 | 7.9 | While somebody still speaks and their words raised the level, no other message takes the warning back. A code that the other person says or types in that moment counts as an answer to those words, and so does "I shared it" | A caller who does not stop talking would otherwise never have a final request, and the code would pass without HELP NOW |
| 2026-12-26 | 7.9 | When the final words never come, because the call or the listener broke, the warning stays | Whoever saw it must not see it go away because of a broken line |
| 2026-12-26 | 7.9 | The final words make a sound after all when the level is higher than the one that was heard | "Silent" in rule L9 is about the same warning, not about a worse one |
| 2026-12-26 | 7.9 | What the listener heard up to 10 seconds after the end of a call still counts | The last sentence is often the request |
| 2026-12-26 | 7.9 | A request from an earlier call that is still open warns again as soon as the next call begins | The rules sound once in each call from WARN on. This is what the reference does |
| 2026-12-26 | 7.9 | The line on the phone uses the words of the card: "Hang up" and "They want your code." A warning about another chat uses the words of the push | No new text. The card over the lock shows the same words |
| 2026-12-26 | 7.9 | The tone is two rising notes, twice, 0.35 of full loudness, made by the program | It is part of the sound of the call, so its loudness follows the person's own setting and the phone takes it out of the microphone |
| 2026-12-26 | 7.9 | Known, not fixed: during a call the app stays connected in the background, so a new message without a warning makes no notification until the call ends or the app is opened | Rule R4 asks for warnings. An ordinary message can wait |
| 2026-12-26 | 8.1 | `conversation_members` gets the column `decision_seq`: the number of the last decision that was cleaned up | The phone keeps the decision with the highest number (rule L6). Without this, a chat that was quiet for 90 days would never show a warning again |
| 2026-12-26 | 8.1 | Feedback goes together with its decision, not by its own time | Its time comes from the clock of the phone, which can be wrong by years. It is never kept longer than 90 days |
| 2026-12-26 | 8.1 | A report that is still open stays, but loses its link to a message older than 90 days | The team still has to look at it. Of that message nothing is there any more |
| 2026-12-26 | 8.1 | A session that was ended says for 30 days why; one that nobody ended goes when it is over | A phone that comes back late should show "Signed in on another phone" and not only "Sign in again" |
| 2026-12-26 | 8.1 | The public machine writes its logs to journald, with one file for each day and 30 days at most | Docker's own log files can be limited by size only. `check_pilot.sh` uses them, because Docker Desktop has no journald |
| 2026-12-26 | 8.2 | The rest is deleted within an hour, not after 7 days | Nobody can take the deletion back, so there is nothing to wait for. A phone that was off all the time then shows "Sign in again" and not "Your account was deleted"; this happens only when the team deletes an account |
| 2026-12-26 | 8.2 | A running call ends when one of the two accounts is closed, by the person or by the team | Otherwise the two would go on talking in a room of an account that is gone. The commands of the team are another program, so the server looks every 5 seconds |
| 2026-12-26 | 8.2 | The phone keeps the name of a deleted person beside the old chat | Rule R9 leaves the chat on the phone of the other person. Without the name nobody would know whose chat it was |
| 2026-12-26 | 8.2 | What stays beside the hash of rule R9: the account's UUID in the logs, and the encrypted backups, both 30 days at most | Neither can be changed afterwards. The deletion is repeated after a backup is put back (8.3). To check with the privacy owner (Q7), together with the text in the app, which says "within 7 days" |
| 2026-12-26 | 8.3 | Backups are encrypted with GnuPG for a public key. Two people of the team keep the private half | It is in the image of PostgreSQL already. Whoever breaks into the machine cannot read old backups |
| 2026-12-26 | 8.3 | Sign-in codes are left out of the backups too | They are over after 10 minutes, and they stand beside emails of people who maybe never joined |
| 2026-12-26 | 8.3 | The hashes of deleted accounts are also written to a file beside the backups, at most 5 minutes later | When the database is lost, the list in it is lost too, and nobody would know whom to delete again |
| 2026-12-26 | 8.3 | After a restore the numbers of messages and decisions jump by 1,000,000 | The phones keep the decision with the highest number (rule L6). They already have higher ones than the old database knows |
| 2026-12-26 | 8.4 | The limit for one address is 400 requests at once and 1,200 a minute (was 100 and 600) | Opening the app takes 7 requests, and an iPhone that rings asks every 2 seconds. A room of 40 phones behind one Wi-Fi needs both. The limits for sign-in, search, calls and voice notes stay: they count for one account or one email |
| 2026-12-26 | 8.5 | Only somebody in the own contacts or chats can be reported. For everybody else the answer is `not_found` | The same answer as for an account that does not exist, as in 4.7 |
| 2026-12-26 | 8.5 | The team does not see who reported, and `suspend` closes the open reports about that account | The team does not need it to decide, and a name could be passed on |
| 2026-12-26 | 8.5 | Feedback about a decision that the server does not know is answered with `rejected` and its `client_id` | The answer `error` names no message, so the phone sent it again after every break. The contract has `rejected` already |
| 2026-12-26 | 8.6 | PostgreSQL writes no failed statement into its log any more | It would repeat the values of the statement. The server writes the kind of the error and where it happened |
| 2026-12-26 | 8.6 | The scan does not use the rules of the masking, and it looks at every new column by itself | A mistake in the masking must not hide itself. Only the seven columns with a person's own data are left out |
| 2026-12-26 | 8.7 | The keys of the queue lie in files of the server's own, and `EDRAK_QUEUE_KEY` is gone | A setting can be read with `docker inspect` and stands in every copy of `.env`. And nobody has to remember the change every 30 days |
| 2026-12-26 | 8.7 | When the volume with the keys is lost, what waits for a phone is lost | A copy elsewhere would open every old copy of the database. The sender sees one tick, and can write again |
| 2026-12-26 | 8.8 | The listener hears every microphone of a person, 3 at most. With more the call shows "Not checked" | The other phone plays all of them. Rule R10 |
| 2026-12-26 | 8.8 | Open for the team, before Google sign-in goes on: whether an address outside Gmail and Workspace needs an email code too | Google itself says that it does not vouch for such an address. Rule R1 would change, and it needs a new text |
| 2026-12-26 | 8.8 | Open for the team: whether the app hides its content in the list of open apps | It would also stop screenshots, which people need as proof of a scam |
| 2026-12-26 | 9.1 | The shared test is a part of `edrak_ai`, not only of the tests | The same check runs when a release is put together and when the server takes it (9.4) |
| 2026-12-26 | 9.1 | It also demands: no words in silence, no connection to another computer, the same answer for the same input, also with 4 readings at once | The server reads for several people at the same time. Words from nothing would warn about nothing |
| 2026-12-26 | 9.2 | A model is a folder with `model.onnx`, `tokenizer.json` and `model.json`. The outputs are probabilities, one column for each request, mention and update, and `model.json` says what each column is | The model can be trained with other columns without a change of the code |
| 2026-12-26 | 9.2 | **For the AI team:** the training must build its input with `TextInput` of `text_input.py`. The signs `[open]`, `[prev]`, `[now]`, `[me]` and `[other]` must be special tokens of the tokenizer | What the model sees in the app must be what it learned. With special tokens nobody can write such a sign in a message |
| 2026-12-26 | 9.2 | A message that is longer than the 128 tokens is read in several pieces that overlap by 16 tokens. The highest probability counts | Otherwise the end of a long message would stay unread and look checked (rule R10) |
| 2026-12-26 | 9.2 | Probabilities below 0.05 are not stored | Every message would write about 70 numbers that say nothing |
| 2026-12-26 | 9.2 | `onnx` 1.24.0 joins the packages for development. The server does not get it | It writes the random model |
| 2026-12-26 | 9.3 | The adapter cuts the sound as design 9.1 says: a stretch ends at a pause of 0.5 s or after 30 s, is read again every 2 s, and only words on which two readings agree are provisional | D-095. Every speech model gets the same way, so they can be compared |
| 2026-12-26 | 9.3 | **Mended:** a voice note with a voice, but without a recognised word, is now "Not checked" | Before it counted as silence and looked checked, for example a note in another language (rule R10) |
| 2026-12-26 | 9.3 | The share of voice in a stretch counts without the pause at its end | With the pause a short "yes" would be under 30 % and get lost |
| 2026-12-26 | 9.3 | A long voice note is cut at its quietest moment between second 20 and 30, not always at second 30 | A cut through a word can hide it |
| 2026-12-26 | 9.3 | The text model gets speech in small letters and without signs, as design 9.3 (A4.7) says | Each recogniser sets them in another way |
| 2026-12-26 | 9.3 | Known limit: in a call, a stretch with a voice and no recognised word is passed over, and the call still shows that it is checked | One cough would otherwise switch the sign. The team decides when the real model is there: how often it happens is not known yet |
| 2026-12-26 | 9.4 | A release folder is named after its content, and nothing in it ever changes | So a release id always means the same parts, and going back is exact |
| 2026-12-26 | 9.4 | Rule packs are code in this repository. A release only names one | Rules that decide about people go through review and through the golden set. A folder of models cannot bring in code |
| 2026-12-26 | 9.4 | A release with other masking rules than the program is refused | Masking runs before anything is stored. Changing it is a change of the program |
| 2026-12-26 | 9.4 | When a chosen release turns out to be damaged, the server stays with the one it has and writes that into the database | The database always says what really decides |
| 2026-12-26 | 9.4 | `release back` goes to the release that this one replaced when it was first used | That order never runs in a circle |
| 2026-12-26 | 9.4 | The listener loads the speech model from its own copy of the release folder. It connects again only when the speech model changed | A new text model does not interrupt calls |
| 2026-12-26 | 9.5 | The switch is `EDRAK_STAND_IN_TEXT=allow`, and it stands empty in `infra/pilot.env.example` | The team has to write the word itself. Then nobody starts a pilot with the stand-in without knowing it |
| 2026-12-26 | 9.5 | Only the text model stops the start. A stand-in in another slot does not | So says the plan. Without speech or link model the phones show "Not checked" or "Basic checks only" for that part |
| 2026-12-26 | 9.5 | **Mended:** ONNX Runtime 1.32 sends events about its use to Microsoft by default. It is switched off in `edrak_ai`, before it is loaded | Nothing about how EDRAK is used may leave the server. The tests of tasks 9.2 to 9.4 on the laptop ran without the switch, with made-up texts only |
| 2026-12-26 | 9.6 | A release passes when no answer is one that the golden set forbids. "Not as wanted" is only listed | The plan says "no broken never rule". Whether a model is good enough is measured on other data by the AI team |
| 2026-12-26 | 9.6 | A text model may take 128 tokens at most. The adapter refuses more | Design A6. A longer input would take longer than the golden set shows |
| 2026-12-26 | 9.6 | The keyword stand-in does not pass: 11 of 113 answers are forbidden ones, 7 of them say SAFE where a warning belongs | It was never meant to protect. So a pilot with it needs the team's clear yes (task 9.5), and testers must know it |
| 2026-12-26 | 10.1 | Alarms come from the server itself and by email, without another service | Nothing about EDRAK goes to a new company, and nobody has to look after one more program |
| 2026-12-26 | 10.1 | GitHub looks from outside whether the machine is alive | A dead machine cannot send an email. GitHub is there already and free. It can be late by some minutes, which is enough for a pilot |
| 2026-12-26 | 10.1 | An alarm needs two bad looks, and is over after five good ones | One short gap is no reason to wake somebody, and something that comes and goes must not fill the mailbox |
| 2026-12-26 | 10.1 | The clean start keeps the backups and makes one more before | A mistake can be taken back for 30 days |
| 2026-12-26 | 10.4 | A test action counts as "warned before" only when the warning was really on the screen, after the last action in this chat | The evaluation plan says "a WARN shown strictly before that moment". An old warning must not count for a new scam |
| 2026-12-26 | 10.4 | **Mended:** the app told the time at which a warning was seen by the phone's own clock. Now it is the clock of the server | A phone can be seconds wrong, and O5 asks for 3 seconds. What remains is the way of one message, about 0.2 s |
| 2026-12-26 | 10.4 | The delay in a call counts from the last word that asks, as the evaluation plan says. When no word is marked, from the end of the stretch | The same words as the marks of a voice note |
| 2026-12-26 | 10.4 | The report is made of what is kept 90 days, and nothing extra is stored for it | The privacy text promises 90 days. So the team makes the report before the end of the pilot |
