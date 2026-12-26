# Copy table: every text the user sees

This file started as Appendix E of `docs/PLAN.md` and replaces it: change texts here. A new text goes here first and is approved at
the next stop. Section numbers (E.1 to E.6; E.7 was added in task 1.3) are the ones the plan uses.

The server sends a template and facts; the phone
turns them into these texts. Every warning has a reason and a safe next step (NFR-U01). `{name}` is the claimed company or the saved name.
A star (*) marks a text that differs a little from the approved picture, for safety (Q11).

| Template from the server | Where the texts are |
|---|---|
| `warn:request` | E.1 and E.2: the warning card |
| `caution:...` | E.3: the pill |
| `help_now:done_request`, `help_now:handed_over`, with `help_now:steps` | E.4: the Help now page. For `handed_over` the objects are in `facts.objects` |

## E.1 Texts by object

The object comes from `reason.facts.object_type`. For MONEY the action decides as well.

| Object | WARN title | Line under it | Second button | {thing} |
|---|---|---|---|---|
| OTP | Don't share the code | No bank or friend needs it. * | I shared it | your code |
| PIN | Don't share your PIN | No bank ever asks for it. | I shared it | your PIN |
| PASSWORD | Don't share your password | No real support asks for it. | I shared it | your password |
| ACCOUNT_LOGIN | Don't share your login | No real support asks for it. | I shared it | your login |
| CARD | Don't send card details | Real payments use a payment page. | I shared it | your card details |
| ACCESS_ID | Don't share the access ID | It lets them control your phone. | I shared it | control of your phone |
| REMOTE_ACCESS | Don't give access | No support team needs your phone. | I gave access | control of your phone |
| APP | Don't install the app | It could control your phone. | I installed it | you to install an app |
| MONEY, send | Don't send money yet | Reason line (E.2) | I sent it | your money |
| MONEY, receive or pass on | Don't pass money on | No real job asks for this. | I did it | you to pass money on |
| IBAN | Don't share the account number | Reason line (E.2) | I shared it | your account number |
| LINK | Don't open the link | Link line (E.2) | I opened it | you to open a link |
| NATIONAL_ID | Don't send your ID | It can be used in your name. | I sent it | your ID |
| PHOTOS | Don't send photos | They can be used in your name. | I sent them | your photos |
| SETTING | Keep the setting on | No real company asks for this. | I turned it off | you to turn off a setting |
| VERIFICATION | Don't skip the check | No real company asks for this. | I skipped it | you to skip a check |
| CHANNEL, OTHER, empty | Stop and check first | Reason line (E.2) | I did it | something risky |

First button in a chat: "Block". In a call the title is "Hang up", the line is "They want {thing}." and the first button is "End call".
The warning pill, the Shield rows and the call list use "Asked for {thing}", or "Asked {thing}" when the thing starts with "you".

Two exceptions for the line of the table:

- If a link with medium or high risk is part of the request, the link line replaces it.
- For CARD without `facts.rule_line` (the card was asked together with a link), the reason line replaces it.

## E.2 Lines that depend on the facts

**Link line**, the first that fits:

| Fact | Text |
|---|---|
| `lookalike_of` | It copies {site}. |
| `domain_age_days` below 30 | The site is {n} days old. (For 1: The site is 1 day old.) |
| `shared_host` | It is on a free site builder. |
| Nothing else | The site is new or hidden. |

An age of 30 days or more is never shown: under a warning it would calm the user.

**Reason line**, the first that fits:

| Fact | Text |
|---|---|
| A link with medium or high risk | The link line |
| `saved_contact` | New account with {name}'s name. |
| `claims_to_be` | {name} is not verified. |
| Rushing | They are rushing you. |
| Scaring | They are trying to scare you. |
| Easy money | Easy money is a common trick. |
| Secret | They want you to keep it secret. |
| "Don't check" | They told you not to check. |
| Nothing else | You can't be sure who this is. |

## E.3 CAUTION pill (up to two lines)

| Template | Text | Short line in Shield |
|---|---|---|
| `caution:request` | They want {thing}. Check who they are first. | Asked for {thing} |
| `caution:new_contact_request` | New contact wants {thing}. Check who they are first. | Asked for {thing} |
| `caution:known_contact` | Unusual for them? Check on their usual number. | Unusual request |
| `caution:known_contact_done` | You may have done it. Not sure it was right? Call your bank. | Done, not sure |
| `caution:move_channel` | Stay here. EDRAK can't protect you there. | Asked to switch apps |
| `caution:young_link` | New or hidden site. Enter nothing there. | Sent a new or hidden site |
| `caution:unclear_words` | Hard to hear. Share nothing yet. | Unclear request |
| `caution:dropped_request` | It looked like a scam. Don't do it. | Took a request back |
| `caution:early_tip` | Says it's {name}. Not verified. Share nothing. * | Claimed to be {name} |
| `caution:name_match` | New account with {name}'s name. Check on their usual number. | Uses {name}'s name |
| `caution:language_not_checked` | EDRAK can't check this language yet. Send no codes or money. | Not checked |

When `{name}` is empty in `early_tip`, write "a company".

## E.4 HELP NOW

Under the title: "Do these now." Progress: "{n} of {m}". The rows are the reference `HELP_STEPS`, one step per row. When several things were done,
use the first two items of `help.items`, one after the other, without repeating a row. The title comes from the first item. (C) marks a row with the
"Call" button.

| Object | Title | Rows |
|---|---|---|
| ACCESS_ID, REMOTE_ACCESS | You gave access | Turn off the internet on this phone / Uninstall the app they asked for / Call your bank from another phone |
| APP | You installed the app | The same three rows |
| OTP | You shared your code | Call your bank or the app (C) * / Change your password / Sign out other devices |
| PIN | You shared your PIN | Call your bank (C) / Block the card / Change the PIN |
| PASSWORD | You shared your password | Change the password / Sign out other devices / Call the official support number |
| ACCOUNT_LOGIN | You shared your login | The same three rows |
| CARD | You shared your card | Call your bank (C) / Block the card / Check recent payments |
| MONEY, send | You sent money | Call your bank or wallet (C) / Ask them to stop the transfer / Keep this chat |
| MONEY, receive or pass on | You handled their money | Send nothing more / Tell your bank or wallet (C) / Keep this chat |
| NATIONAL_ID | You sent your ID | Tell your bank (C) / Watch for accounts, SIMs or loans in your name / Tell the police if it is misused |
| PHOTOS | You sent photos | The same three rows |
| SETTING | You turned off a setting | Turn it back on / Call your bank (C) |
| VERIFICATION | You skipped a check | Call the company on its official number |
| LINK, IBAN, CHANNEL, OTHER, empty | You did what they asked | Call the company on its official number / Keep this chat |

Last button: "Report {name of the person}". Call button without a saved number: "Use the number on your card".

## E.5 Other texts on the approved screens

| Place | Text |
|---|---|
| Welcome | EDRAK / إدراك / Chat freely. / We catch the scams. / Continue with Google / Use email |
| Footer and titles | Chats / Calls / Shield |
| Filters | All / Unread / Flagged; on Calls: All / Missed / Flagged |
| Chat list | typing / Yesterday |
| Calls list | Warned, {time} / Missed, {time} / {n} min |
| Under a name | Verified / Not verified / Uses {name}'s name / Not in your contacts |
| Code in the chat box | Looks like a code. Hold to send. |
| After a block | {name} blocked / Undo |
| Warning pill button | Show |
| Call status | Protected / Flagged / Not checked |
| Shield | Protection is on / Some checks are off / Protection is off; rows Chats / Voice notes / Calls, each with On / Basic checks / Not checked; Recent / Report a scam |

## E.6 New texts, proposed

They are approved together with their screens at the stop after task 2.22.

| Place | Text |
|---|---|
| Message state | Sending / Not sent. Try again / Not checked |
| After a block | You blocked {name}. / Unblock |
| Deleted account | This account was deleted. |
| Empty Chats | No chats yet. Start one. |
| Search or filter without a result | Nothing found. |
| Days and times | Today / Mon to Sun / 12 Dec / 9:41, or 9:41 AM when the phone is set so |
| Calls list, a call without a talk | Declined, {time} / Busy, {time} / No answer, {time} |
| Empty Calls | No calls yet. |
| Empty Shield | No warnings. Good. |
| Offline | No connection. Messages wait here. |
| Something failed because there is no connection | No connection. Try again. / OK |
| Email sign-in | Your email / Send code / Enter the 6 digits we sent to {email} / Send again / Code sent. / Continue |
| Sign-in errors | Wrong code. {n} tries left. (1 try left.) / This code is too old. Send a new one. / Too many tries. Wait {n} minutes. (1 minute.) / Something went wrong. Try again. |
| Invite | Enter your invite code / This invite does not work. |
| The email with the code (task 4.3, to be approved at the stop after 5.10) | Subject: Your EDRAK code / {code} is your EDRAK code. It works for 10 minutes. / Did you not ask for it? Then ignore this email. Give this code to nobody. EDRAK never asks for it. |
| Consent | Before you start / the privacy text below / I am 18 or older / EDRAK may check my messages, voice notes and calls / I agree / Not now |
| Consent, after "Not now" | EDRAK needs your OK / EDRAK can only protect you when it may check your messages, voice notes and calls. You also have to be 18 or older. Without this you cannot join. / Back / Leave |
| Your name | Your name / People see this name in chats and calls. / Continue |
| The email to the team about a report (task 8.5; no user sees it) | Subject: EDRAK: a new report / Somebody reported a person or a message in EDRAK. Look at it within a day: the command is "reports" (docs/RUNBOOK.md). / This email comes once an hour at most, so there can be more than one. |
| New chat and new call | Add by email / No contacts yet. Add one. |
| Contact search | Their email / Find / No EDRAK account with this email / Save as / Save / Message / Call |
| The person | Not in your contacts / Their own name: {name} / Verified business / Official sites / Message / Call / Save as / Save / Remove from contacts / Block / Unblock / Report {name} |
| Permissions | Let EDRAK ring / Notifications, so calls can ring / Microphone, for calls and voice notes / Full-screen calls, so a locked phone can ring / Allow / On / Settings / Test ring / Stop / Continue |
| Permission refused | Without notifications, calls do not ring. Warnings stay inside the app. / Without the microphone, you cannot call or record voice notes. / Without this, a call on a locked phone may stay unseen. |
| Test ring | It rings for 10 seconds. / Nothing rang. Try again. |
| Phones that stop apps, title | Some {maker} phones stop apps in the background |
| Samsung | In the settings open Battery, then Background usage limits. Add EDRAK to the apps that never sleep. |
| Xiaomi, Redmi, POCO | In the app settings turn on Autostart. Under Battery saver choose No restrictions. Under Other permissions allow Show on Lock screen. |
| Oppo, Realme | In the app settings open Battery usage. Allow background activity and auto launch. |
| Vivo | In the app settings open Permissions and turn on Autostart. Under Battery allow background use. |
| Infinix | Open Phone Master, then Auto-start. Turn on EDRAK. |
| Phones that stop apps, button | Open settings |
| iPhone, the question for the microphone | EDRAK uses the microphone for calls and voice notes. |
| Call notice | EDRAK checks this call for scams. The audio is not recorded. / Accept / Decline |
| Call notice, no speech model | This call is not checked for scams. / Continue |
| Call | Calling / Ringing / Connecting / Reconnecting / Busy / No answer / Declined / Call ended |
| The bar on other pages while a call runs | Back to the call |
| Link sheet | {site} / New or hidden site / Copies {site} / Not checked yet / No risk found / Copy / Open |
| Details sheet | Not a scam / Report / Thanks. Saved. |
| Report | Report a scam / Report {name} / It's a scam / Fake identity / Abuse / Something else / Send |
| Report a scam that EDRAK missed | Which chat? / Which message? / No messages to report. / Send / Thanks. Saved. / OK |
| Menu of a message | Copy / Report a scam |
| Menu of a chat | Report a scam / Report {name} / Block / Unblock |
| Test payment, only in the pilot | Test payment / This is only a test. No money moves, and nothing you type is kept. / Amount / Pay / Test code / Send / Thanks. Saved. / OK |
| A person whose name is empty | No name |
| A list that takes long to come | This takes longer than usual. |
| System pages | Update EDRAK to go on / You signed in on another phone / Not you? Sign in here again. That signs the other phone out. / This account is suspended / Your account was deleted / Please sign in again / OK |
| Push, and the lines about a chat that the app shows itself during a call | New message / Check this chat before you reply / Missed call / EDRAK call |
| The line of the phone about a warning in the call, when EDRAK is not on the screen | Hang up / They want {thing}. |
| Apple's call page, somebody who is not in the contacts | {name} (not in your contacts) |
| Settings of an Android phone, the kinds of notifications | Messages / Calls / Call in progress |
| My profile | Your profile / Your name / People see this name in chats and calls. / Your bank's number / It stays on this phone. Help now calls it. / Save / Calls and notifications / Blocked people / Privacy / About / Sign out / Delete my account |
| Blocked people | Nobody is blocked. / Unblock |
| About | EDRAK {version} / Licences |
| Sign out | This deletes your chats from this phone. / Sign out / Cancel |
| Delete account | Delete my account / This deletes your account and its data within 7 days. Chats on other people's phones stay. / Delete / Cancel |

**Privacy text. Draft: the privacy owner writes the final one before task 10.2.** The app shows the word "Draft" above it.

- EDRAK checks messages, voice notes and calls for scams, the ones you get and the ones you send.
- The audio of calls is not recorded. Messages and voice notes are deleted from our server when they were delivered and checked.
- Codes, card numbers and other private numbers are hidden in what EDRAK keeps of a check. That is deleted after 90 days.
- Only you see your warnings.
- These services help us. Google Firebase and Apple wake the app. Google signs you in, if you choose it. An email service gets your address to send the code. Site registries get the names of sites in links, and Google Safe Browsing gets a shortened code of them. TestFlight, Firebase or Google Play know your email if you install the app from them. None of them gets your messages. A hosting company holds the encrypted disk of our server.
- You can delete your account at any time. Its data is deleted within 7 days.

"No risk found" is used instead of "Safe": EDRAK never says that a link is safe.

## E.7 Read aloud only, proposed

Phones read these texts to people who cannot see the screen. They are not visible. Most come from the approved screens.

| Place | Text |
|---|---|
| The "!" on a picture, and an orange row of Shield | Warning |
| A yellow row of Shield | Caution |
| The seal beside a name | Verified |
| Warning card, the cross | Hide warning |
| Help now, the cross | Close |
| Ticks | Sent / Read |
| My own message, before its text | You |
| A message with marked words, before its text | EDRAK marked words in this message. |
| Voice note | Voice note / Voice note. EDRAK marked the part with the request. / Play voice note / Pause voice note |
| A list or a button that waits for the server | Loading |
| Recorder of a voice note | Recording / Cancel / Stop / Play voice note / Pause voice note / Send |
| Chat box | Record a voice note / Send / Send. Hold for 1.5 seconds to send a code |
| Help now, the circle | Mark step {n} as done / Mark step {n} as not done |
| Footer | New chat / New call / Shield, new alert |
| My picture at the top | Your profile |
| Bar over a chat | Back / Call / More |
| Chat list, the number | {n} unread |
| Calls list, a row | Call {name} |
| Call | Back to chat / Speaker / Mute / End call |
| Somebody calls, the two round buttons | Decline / Answer |
