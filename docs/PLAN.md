# EDRAK app: the full implementation plan

Version 1.1, 24 December 2026. Status: proposed, waiting for the team's yes on section 3.

This plan covers the whole software part of EDRAK: the phone app, the server, the database, the APIs and the calls.
The AI models are still being developed. Their places are ready in the plan and marked **TO BE DONE (AI)**.

It is written for Claude Code working in the main repository, and for the team. It is one plan with one order.

| Repository | Use |
|---|---|
| Main repository (GitHub: `EDRAK-Multimodal-AI-Based-Fraud-and-Scam-Detection-from-Speech-and-Text`) | All the software. It exists, it is empty, and the four team members have access |
| Research repository (`edrak-grad-research`) | Design, data, models, papers. The app never depends on it at run time |

**How to read it.** Sections 1 to 5 are the overview. Section 6 is the work, task by task. Section 7 is the database,
section 8 holds rules R1 to R10, and the appendices hold the details. The tasks point to them.

## 1. Main constraints

| # | Constraint |
|---|---|
| C1 | **One code base that runs on Android and iPhone.** The choice is Flutter (language: Dart). See section 2 |
| C2 | The UI is built first, against a fake back end. The server comes after it |
| C3 | AI parts are plug-ins. Everything works with stand-ins, and a model is added later without changing the app |
| C4 | The look is the approved one: dark only, black and white, colour only for warnings, footer A. Only named things change |
| C5 | Raw private values are never stored or logged. Masking comes before storage (SEC-01). The only exception is the encrypted delivery queue |
| C6 | EDRAK never opens, fetches or previews a link (P17). Only the user can open one, from the link sheet, in the phone's browser |
| C7 | Warnings go only to the protected person, never to the other party |
| C8 | English only in version 1. Arabic text must still display correctly, with the "Not checked" mark |
| C9 | The app never claims protection it does not have (rule R10) |
| C10 | The tested rule file is reused, not written again. The live engine around it follows rule R7 |

**Out of version 1:** groups, images, files, QR codes, video, link previews, Arabic analysis, business API, phone-number sign-in, more
than one phone per account. Two requirements of the SRS have no part in the current design, so they are not planned here either: FR-09
(tone and pace of speech) and FR-14 (conversation stage).

## 2. The framework: Flutter

| | Flutter | React Native | Compose Multiplatform |
|---|---|---|---|
| Android and iPhone from one code base | Yes | Yes | Yes |
| Official LiveKit SDK for calls | Yes: 2.16.0, 22 Dec 2026 | Yes: 3.2.0, 17 Nov 2026 | No. Only separate Android and Swift SDKs |
| Official example with iPhone calling (CallKit) | Yes. Its audio functions are still marked experimental | Through other packages | We would write it ourselves |
| Our UI (glow, wallpaper, footer springs) | Drawn by Flutter itself, so it looks the same on both phones | Needs an extra drawing library | Drawn by Compose itself |
| Building for iPhone without a Mac | A cloud Mac that we set up | Easier: Expo has its own cloud build | A cloud Mac that we set up |
| Language | Dart | TypeScript | Kotlin |

**Choice: Flutter 3.50 with Dart 3.14.** It draws our UI the same way on both phones, and LiveKit supports it well. Ringing on a locked
phone needs small native parts in **all three**: Kotlin on Android, Swift on iPhone.

**If calls fail in tasks 1.9 or 3.8:** the Flutter UI stays, and the call part moves to LiveKit's own Android and Swift SDKs. Changing the
framework would not fix a CallKit problem.

This replaces the earlier decision of a native Android app (D-075 H2, design A1, M6 component C-01). The server side of the design does
not change.

**What the iPhone needs**

| Need | Why | When |
|---|---|---|
| A Mac in the cloud (GitHub macOS runner) or a real Mac | iPhone apps cannot be built on Windows | From task 0.7 |
| Apple Developer Program, 99 USD a year | Installing on a real iPhone in a lasting way, push, call ringing and TestFlight | From task 3.7. Without it, the iPhone version stops at the simulator |
| A real iPhone | CallKit does not work on the simulator | From task 3.7 |

Until task 3.7, the iPhone version is checked on the simulator of the cloud Mac, so problems show early.

## 3. Before starting

### 3A. Questions to confirm

Work can start with the defaults. If the team decides something else, change the row here and note it in `docs/DECISIONS.md`.

| # | Question | Default used in this plan |
|---|---|---|
| Q1 | The team accepts Flutter instead of native Android | Yes |
| Q2 | Main repository public or private? It is **public** now | **Public**, decided on 24 December 2026 (`docs/DECISIONS.md`). The default was private until the team agrees who owns the results (A15.12 is open). Private costs iPhone build minutes: GitHub Free includes 12 USD a month and a Mac costs 0.062 USD a minute, about 190 minutes. Public repositories build for free |
| Q3 | The palette and the call warning look | Page 1 (black and white), option 5a (ember glow), footer A |
| Q4 | Hold-to-send for codes (screen 3b) | On |
| Q5 | The **+** button in the chat box. Files are out of version 1, so it has no job | Hidden. In pilot builds it opens "Test payment" |
| Q6 | The **keypad** button in a call. EDRAK calls have no keypad tones, so it has no job | Removed. Three buttons stay: Speaker, Mute, End call. The arrow at the top goes back to the chat |
| Q7 | The call notice on an iPhone when the app is not on the screen (rule R3). Our screen cannot show there | A short spoken notice, and hanging up means no. This changes design §9.4 and needs the privacy owner's yes |
| Q8 | App id, which can never change after the first store upload | `com.edrakteam.edrak` |
| Q9 | Where the public server runs. Calls need a public address | One small Linux server from task 5.8. Before that, a laptop |
| Q10 | Sign-in on iPhone | **Email only.** With a Google button, Apple also asks for a sign-in that hides the email, and EDRAK finds people by their email. Android has Google and email |
| Q11 | Small text changes compared with the pictures, for safety (Appendix E, marked with *) | Yes |

### 3B. What the team must supply

| What | Who uses it | Before task |
|---|---|---|
| Two Android phones with Google services (one is enough until 1.9) | Glow check, call check, all real-phone tests | 1.5 |
| A free Firebase project owned by the team | Push on Android, Google sign-in | 1.9 |
| Apple Developer account and an iPhone | Real iPhone builds, ringing | 3.7 |
| Google sign-in ids (web and Android), with the fingerprint of the shared signing key | Google sign-in | 4.5 |
| An email sending service and a sender address | Sign-in codes. Until then the codes go to a local test mailbox | 5.8 |
| A small public Linux server and a domain name | Tests over mobile data, then the pilot | 5.8 |
| About 30 Egyptian names (banks, wallets, companies) with their official sites | Look-alike links. Until then a test list | 6.2 is finished |
| If possible, a Samsung, a Xiaomi and an Oppo, Realme or Infinix phone to borrow for one day | Ringing tests | 7.4 |
| The two spoken notices of rule R3, about 5 seconds of English audio each | iPhone calls | 7.6 |
| Consent text, privacy text and the age rule from the privacy owner. Until then a draft marked "draft" | Sign-up | 10.2 |
| A Google developer account: the free limited type, or Google Play | Giving the Android app to testers | 10.2 |

## 4. How the system fits together

```
Phone app (Flutter, Android + iPhone)
   | HTTPS (REST)      actions: sign in, contacts, calls, voice-note upload
   | WSS (WebSocket)   live traffic: messages, warnings, receipts, call states
   | WebRTC            call audio
   v
Caddy (TLS) --> Server (FastAPI) --> PostgreSQL
                  |  delivery queue: raw content, encrypted, deleted when delivered and checked
                  |  protection engine: mask -> card -> text model -> tracker -> rules
                  |  push: FCM (Android), APNs (iPhone)
                  v
              LiveKit server <--hidden, listen only-- Listener (audio -> speech model)
                                                        |  text segments back to the server (WSS)
```

| Part | Technology | Note |
|---|---|---|
| App | Flutter, Riverpod, go_router, Drift with an encrypted SQLite | Chat history lives only on the phone |
| Server | Python 3.12, FastAPI, SQLAlchemy, Alembic | One process, one machine in version 1 |
| Database | PostgreSQL 18 | Section 7 |
| Calls | LiveKit server 1.14, self-hosted | Audio is never recorded |
| Listener | Python, LiveKit client SDK | A separate process that connects outwards, so it can run on the laptop that has the GPU (D-094) |
| AI package | Python, `ai/` | Interfaces, stand-ins now, real models later |

**One message, step by step**

1. The phone sends the text with its own `client_id`.
2. The server gives it an `event_id` and a `seq`, puts the encrypted text in the queue, and answers `accepted`.
3. The server delivers it to the other phone at once. A warning never delays a message.
4. The engine masks the text **once**, then works **once for each of the two people**, because each has their own view, requests and level.
5. The masked results, the new state and the decision are saved together, in one database transaction.
6. Each decision goes only to its own person.
7. The raw text is deleted when the phone has it **and** the engine has finished with it.
8. When a warning appears on the screen, the phone reports the time (P18 and NFR-01 of the design).

**Outside services and what they receive.** The consent text must name them.

| Service | What it receives | Why |
|---|---|---|
| Google Firebase (Android), Apple push (iPhone) | The phone's push address and ids. No names, no message text | Wake the app |
| Google sign-in (Android) | That the person signs in to EDRAK | Sign-in |
| The email service | The email address and the sign-in code | Sign-in |
| Site-age registries (RDAP) | The site name only | Young sites |
| Google Safe Browsing (optional) | The start of a hash, never the address | Known bad sites |
| TestFlight, Firebase App Distribution or Google Play | The testers' emails | Install the app |
| The hosting company | Holds the encrypted server disk | Runs the server |

## 5. The order

One sequence, from top to bottom. A phase starts when the phase before it is finished.

| Phase | What | Finished when | Needed by |
|---|---|---|---|
| 0 | Set up the main repository | A fresh clone builds, tests pass in CI, 113 of 113 golden checks pass | First |
| 1 | UI base: tokens, components, fake back end, Android call check | The component gallery is approved, and two Android phones ring and talk | |
| 2 | UI screens | Every screen of phase 2 works on the fake back end | |
| 3 | UI states and real phones | The full UI is approved on real phones | |
| 4 | Server base: database, accounts, contacts | Two real accounts can sign in and find each other | |
| 5 | Messages: chat, voice notes, push, public test server | Two phones chat, also when one was closed | GP2 week 4 (SP2-1), with the call screen |
| 6 | Protection: masking, rules, links, feedback | A scam script warns only the right phone | |
| 7 | Calls | Two phones call each other, also from a locked phone | |
| 8 | Privacy and security | Every check of phase 8 passes | |
| 9 | AI slots | Each slot has a stand-in, a test and a guide | GP2 week 9 (SP2-2, MVP) |
| 10 | Pilot | The app is on testers' phones and one full scenario passes | GP2 weeks 10 and 11 |

**Stops for approval.** Claude stops and shows the result to the team after tasks 1.6, 2.11, 2.22, 3.9, 5.10, 6.12, 7.10 and 10.6.

**If something is missing** (for example the Apple account), only its own tasks wait. Go on with the next task and come back. Task 3.8
must be finished before task 7.5.

## 6. The tasks

### Phase 0: set up the main repository

| # | Task | Done when |
|---|---|---|
| 0.1 | Prepare the Windows machine. Free at least 30 GB (14 GB were free on 24 Dec). Clone into a short path without spaces, such as `C:\dev\edrak`: Android builds can fail on paths with spaces, and `YEAR 4` has one. Install Flutter 3.50.4, JDK 21 (then `flutter config --jdk-dir <its folder>`, because the laptop has JDK 24) and `uv`. Turn on Windows Developer Mode and `core.longpaths`. The Android SDK is already at `C:\Android\sdk` | `flutter doctor` shows no error for Android, and `uv --version` answers |
| 0.2 | Create the skeleton: the first two levels of Appendix A. Also `app/lib/design/` and `app/packages/edrak_calls/`. A folder that is still empty gets a `.gitkeep`. Files that belong to later tasks are not created yet. `.gitattributes` has `* text=auto eol=lf` | `tools/check_tree.py` passes. This first commit goes straight to `main`, because the repository is empty |
| 0.3 | Copy the files of Appendix F, unchanged. Read them with `git -C <research repository> show 1d33944:opus_research/<path>`, not from its working folder: Windows line ends change the hash. Write `contracts/SOURCE.md` with the source commit and the SHA-256 of each file | `tools/check_copies.py` passes, and fails when one letter in a copy is changed |
| 0.4 | Write `CLAUDE.md` (Appendix B), `README.md`, `docs/PLAN.md` (this file), `docs/COPY.md` (Appendix E), `docs/DECISIONS.md` (start with section 9), `docs/PROGRESS.md` (one line per task) | The files exist. At the end of phase 0, every path named in `CLAUDE.md` exists, except `.env` |
| 0.5 | Create the Flutter app in `app/`: Android min 26, target 36; iPhone min 15. One app id on both phones. Two setting files, `config/dev.json` and `config/pilot.json`, given with `--dart-define-from-file`. Install all app packages of Appendix D together once and lock them. No analytics and no crash reporting service | A black screen with the logo opens on Android. An encrypted test database opens there, and `PRAGMA cipher` is not empty |
| 0.6 | Create the Python workspace: `ai/`, `server/`, `listener/`, one lock file. Write `ai/edrak_ai/interfaces.py` (table in phase 9) with a stand-in for each slot. `GET /v1/health` answers. Two small tests run the copied rule file: the golden set, and the mutations (the test calls `run` and `MUTATIONS` of `floor_mutations.py` itself, because its `main` looks for a fixed path). Tests are collected only from `ai/tests`, `server/tests` and `listener/tests`; copied files are left out of the style check | `pytest` passes with 113 of 113 golden checks and 34 of 34 mutations caught |
| 0.7 | CI: app (format, analyse, test, Android build), server (style, tests with PostgreSQL), contracts (examples valid, copies unchanged), secret scan. An iPhone job on a macOS runner, started by hand and once a week: build without signing, start the app on the simulator, save a screenshot | All jobs are green |
| 0.8 | `infra/docker-compose.dev.yml`: PostgreSQL, LiveKit, and Mailpit (a local mailbox that catches sign-in emails). For real phones on the same Wi-Fi: set LiveKit's address to the laptop's Wi-Fi address and open ports 7880 and 7881 (TCP) and 7882 (UDP) in the Windows firewall. If Docker blocks the audio, run LiveKit's own Windows program instead. Also write how to run with the PostgreSQL 18 that is already installed | One command starts the services, and a second device on the Wi-Fi opens the health page |
| 0.9 | Signing: one shared Android debug key and one release key, kept as CI secrets and passed between members privately. The Firebase file `google-services.json` is treated the same way. Without them the app still builds, only push and Google sign-in are off | A clone without any secret builds and runs with the fake back end |
| 0.10 | Working rule: phase 0 is one branch and one pull request. From phase 1 on, one branch and one pull request per task. A second person reviews, and nothing is merged before CI is green | The rule is in `README.md`. It is also set on GitHub if the repository is public or has a paid plan, because the free plan does not protect branches in private repositories |

No licence file is added until the ownership question is answered. Secrets live only in `.env` and in CI secrets. Git ignores `.env`.

### Phase 1: UI base

| # | Task | Done when |
|---|---|---|
| 1.1 | Values from `design/ui_handoff/tokens.json`: colours, type (Readex Pro, bundled with its licence), space, radii, touch size, motion | A test compares the Dart values with the JSON, and another finds no colour written inside a screen |
| 1.2 | Icons and the "!" logo as vectors, the wallpaper tile, the app icon for both phones | The gallery shows each next to its picture from `design/ui_handoff/screens` |
| 1.3 | Basic components: pill button, avatar, filter chip, search field, status chip, snackbar, sheet, step row, empty state | Picture test in every state |
| 1.4 | Chat components: bubble, voice-note bubble, day chip, caution pill, warning card, warning pill, chat box, hold button | Picture test in every state |
| 1.5 | Footer capsule with the round button. Call parts: call circles with calm light and with ember glow, call dock | Picture test in every state, and no visible bands in the glow on a real phone |
| 1.6 | A gallery screen in the dev build with every component and state. **Stop for approval** | The team approves the gallery |
| 1.7 | The protocols: phone (Appendix C) as `contracts/phone_protocol.schema.json` and listener (Appendix C) as `contracts/listener_protocol.schema.json`. One example file per message in `contracts/fixtures/`, made from the same facts as the golden set | A Python test and a Dart test read all examples and accept them |
| 1.8 | The fake back end, with the same interfaces as the real one. Scripts: normal chat, bank scam in chat, bank scam in a call, friend asking for money, look-alike link, Arabic message, offline, slow, empty, part not checking. A dev menu picks the script | The app runs with no server, and each script plays to its end |
| 1.9 | **Android call check**, on a test branch that is not merged: two real phones, LiveKit from task 0.8. The app is closed and the phone locked; a push rings it; answer; talk both ways; the caller cancels a second call. Then: app in the background, a tone in the earpiece and vibration while the microphone is on | Every step works, or the result is discussed now and not later. Results go into `docs/DECISIONS.md` |

Picture tests: the pictures are made and compared **only in CI on Linux**, because Windows draws letters slightly differently.
They protect the look from later changes. The first time, compare with the approved picture by eye, side by side; Flutter and a browser are
never equal dot by dot.

Things to respect: touch targets of at least 48; body text 16; Reduce Motion turns movement into short fades; the dark steps of the glow
move toward red, because dark orange looks brown.

### Phase 2: UI screens

First the approved screens, then the missing ones in the same look. Exact sizes: `design/ui_handoff/html/`. Motion:
`design/ui_handoff/source/`.

**Done when, for every screen in this phase:** it runs on all scripts of task 1.8; it was compared side by side with its picture (if it has
one); a test presses every button; it works on a 360-wide screen and with 200 % text; every text comes from `docs/COPY.md`.
A new text is added to `docs/COPY.md` and approved at the next stop.

| # | Screen | Picture | Notes |
|---|---|---|---|
| 2.1 | Welcome | `01` | Android: Google and email. iPhone: email only (Q10) |
| 2.2 | Shell with footer A: Chats, Calls, Shield | `02`, `02c`, `07` | The label grows from the lit pill. The round button is a pencil on Chats and Shield ("New chat") and a call icon on Calls ("New call") |
| 2.3 | Chats | `02` | Search; filters All, Unread, Flagged; typing; unread count; warning mark; dashed edge for people not saved |
| 2.4 | Chat without warnings | `03` | Text, voice notes, day chips, times, ticks, sending, failed with "Try again" |
| 2.5 | Warnings in chat | `03` | Caution pill, warning card, warning pill after hiding, marked words, two buttons |
| 2.6 | Hold to send a code; block with Undo; the chat after a block | `03b`, `03c` | Rules R8 and R10 |
| 2.7 | Calls | `02c` | Search; filters All, Missed, Flagged; tap a person to call |
| 2.8 | Call | `04` | Without the keypad (Q6). The arrow goes back to the chat, and a bar there returns to the call |
| 2.9 | Warning during a call | `05` | Ember glow, card, "End call" and the second button. Hiding the card leaves a bar at the top until the call ends |
| 2.10 | Help now | `06`, `06b` | Rows from Appendix E. "Call" opens the phone's dialler with the bank number the user saved; if none is saved, it says "Use the number on your card". A closed Help now can be opened again for 48 hours from the chat and from Shield |
| 2.11 | Shield. **Stop for approval** | `07` | States in R10: on, some checks off, off. A row opens its warning |
| 2.12 | Email and code, invite code, age, consent, your name | none | Saying no to consent goes to a page that explains that joining needs it |
| 2.13 | Permissions, with a "Test ring" button | none | Notifications, microphone, full-screen calls. Short help for Samsung, Xiaomi, Oppo, Realme, Vivo and Infinix, which may stop apps in the background. A refused permission shows what will not work and a button to the settings |
| 2.14 | New chat and new call: contact list, add by exact email | none | An unknown email gives a calm "No EDRAK account with this email" |
| 2.15 | Contact page | none | Save name, block, report, call, verified mark. A verified business shows its official sites |
| 2.16 | My profile | none | Name, my bank number (kept on the phone only), blocked people, privacy text, sign out, delete my account, about |
| 2.17 | Call parts: notice, ringing in and out, connecting, reconnecting, "Not checked", ended | none | On iPhone the ringing screen is Apple's |
| 2.18 | Warning details and link sheet | none | A tap on a warning card or pill opens the details: the full reason, "Not a scam", "Report". A tap on a link opens the sheet: site name, risk line, "Copy", "Open". "Open" is missing when the risk is high |
| 2.19 | Voice-note recorder, up to 5 minutes | `03` for the button | Recording, cancel, listen, send. Off while a call is running |
| 2.20 | Report a scam that EDRAK missed, and report a person | none | From the message menu, the chat menu, the contact page and Shield. Shield first asks which chat |
| 2.21 | Pilot only: test payment and test code field | none | The value is never stored |
| 2.22 | System pages: update needed, signed out by another phone, account suspended, account deleted; opening the right chat from a push. **Stop for approval** | none | |

Every warning must reach all five actions of the design: dismiss, "I already did it", block, false alarm, missed scam. The card shows the
first three. "Not a scam" and "Report" are in the details sheet.

### Phase 3: UI states and real phones

| # | Task | Done when |
|---|---|---|
| 3.1 | Every screen has its loading, empty, error, offline and slow state | The checklist `docs/ui_states.md` is complete, one picture per state |
| 3.2 | Worst-case content: long names, no name, one-letter names, 4,000-character messages, Arabic and mixed text, small phones | No overflow in the picture tests |
| 3.3 | Accessibility: labels, reading order, warnings announced at once, contrast of at least 4.5 to 1, Reduce Motion | A pass with TalkBack; the same list again with VoiceOver in task 3.7 |
| 3.4 | Warning order: a stronger warning replaces a weaker one, hiding a card never lowers the level, a late decision never replaces a newer one (Appendix C) | Tests on the fake back end |
| 3.5 | Speed on a mid-range Android phone: a chat of 5,000 messages, and the call screen | Fewer than 1 % late frames; results saved in `docs/PROGRESS.md` |
| 3.6 | The Android build on the team's phones | Installed on 2 phones, every script played |
| 3.7 | iPhone builds: app record, push and time-sensitive notification rights, signing in CI, upload to TestFlight for the team. Built with Xcode 27 or later, which Apple asks for from April 2027. Encryption question and privacy file answered | The app opens on a real iPhone from TestFlight, and the encrypted database opens there |
| 3.8 | **iPhone call check**, on a test branch: the same steps as task 1.9, starting from a closed app on a phone that has been locked for more than a minute. Start from LiveKit's own CallKit example. Check that the Dart part is running when the user answers; if not, start it from the Swift part | Every step works, or the fallback of section 2 is chosen. Results go into `docs/DECISIONS.md` |
| 3.9 | The whole UI on real phones. **Stop for approval** | The team approves the UI |

### Phase 4: server base

| # | Task | Done when |
|---|---|---|
| 4.1 | Settings, logs, errors, size limits and a simple request limit. Logs may hold ids, never message text, emails, tokens or codes. Error answers never repeat what was sent | A test sends known private values everywhere and searches the logs: 0 found |
| 4.2 | The database of section 7, with migrations | Migrations run up and down on an empty database |
| 4.3 | Sign-in with an email code. An invite code is needed only for a new account. In development the email goes to Mailpit | Tests: wrong, old, reused and too many codes |
| 4.4 | Tokens as in R1 | Tests: expired, stolen refresh token, answer lost on the way |
| 4.5 | Google sign-in on Android | A Google account and an email code with the same address give the same account |
| 4.6 | Consent, age, profile, one active phone per account | A second phone signs out the first, and the first shows why |
| 4.7 | Contacts, search by exact email with a limit per hour, block and unblock. Unknown and blocked addresses give the same answer | A third account can never read another pair's data (SEC-04) |
| 4.8 | Team commands: make invites, mark a verified business with its official sites, suspend, delete | Written in `docs/RUNBOOK.md`; each command is logged (task 8.7) |
| 4.9 | Connect the app: sign-in, contacts, profile | Two phones find each other |

### Phase 5: messages

| # | Task | Done when |
|---|---|---|
| 5.1 | The WebSocket: hello with the token in the first message, never in the address; heartbeat; reconnect, waiting a little longer after each failure | Survives airplane mode and a server restart |
| 5.2 | The phone database: encrypted, key in Keychain or Keystore, left out of phone backups. On iPhone the key and the tokens must be readable on a locked phone (`first_unlock_this_device`). On the first run after a new install, old iPhone keys are cleared | A copied database file cannot be read |
| 5.3 | Sending: `client_id`, `seq`, `accepted`, duplicates dropped. The phone keeps unsent messages and sends them again | A message sent 10 times is stored once |
| 5.4 | The delivery queue: encrypted, delivered in order, deleted on `ack` and after the engine is finished, expires after 30 days. The phone sends `ack` only after it saved the item | The row is gone after both; killing the app between receiving and saving loses nothing |
| 5.5 | Delivered, read and typing. The two "up to" numbers are stored, so ticks are right after being offline | Matches the ticks in the UI |
| 5.6 | Voice notes: record (AAC, `.m4a`, one channel), upload, encrypted wait, download, play, delete. No forwarding. The file is deleted when the phone confirms it has it **and** the engine is finished | A 5-minute note works on both phones |
| 5.7 | Push for messages: Android through Firebase, iPhone straight from the server to Apple, so Firebase is never started on iPhone; the Swift part of `edrak_calls` gives the normal push address as well. The push says only "New message": no name and no text | A closed app shows the message after opening |
| 5.8 | The public test server: Linux, Docker, Caddy with TLS, LiveKit with its relay (TURN), real emails. Team only | Two phones on mobile data chat through it |
| 5.9 | Connect the app and leave the fake back end out of the pilot build. Until phase 6 is finished, every message shows "Not checked" and Shield says protection is off | The pilot build has no fake code in it |
| 5.10 | Two-phone test: offline, closed app, bad network, 1,000 messages. **Stop for approval** | Nothing lost, nothing doubled, right order |

### Phase 6: protection

The reference code is a test tool. It passes all golden checks, but some parts are made for the test and must not go live as they are.

| Reference part | Use |
|---|---|
| Tracker, rules, reasons, help steps | **Reuse unchanged** as rule pack 1.2, inside the live engine of R7. P22 (pattern memory) is not in the file; it is TO BE DONE (AI) |
| Card builder | **Write a live version.** The reference handles one link per message, one viewer called "U", made-up delays and word times, and brands read from the test file |
| Masking | **Extend** (task 6.1) |
| Link finder and look-alike check | **Rewrite** (task 6.2) |

| # | Task | Done when |
|---|---|---|
| 6.1 | Live masking: design §9.2 plus the gaps found on 24 Dec. These pass through unmasked today: `my ID is A1234567`, `02 27359999`, `cvv is 123`, a lowercase IBAN, `code: AB12CD`, `my account number is 100023456789`, `1234 is my pin`, `pw is ...`, the second word of a password, spoken pairs such as `forty eight twenty nine thirteen`, a national ID with spaces, a 9-digit code, card expiry, a code inside a web address. `0020 10 1234 5678` is taken for a card. When the language is not supported, or the message answers such a message, mask every group of 4 or more digits. The contract has a fixed list of mask types, so: a letter code is OTP; CVV and card expiry are CARD; a bank account number is IBAN; a landline is PHONE; the digit groups of unsupported languages are PROVISIONAL, which never starts HELP NOW. A code said in two parts keeps its last 12 characters in memory only (design §9.2). Check for a phone number before a card number, with `phonenumbers` | 1,000 made-up values per type: 0 found raw in the database, the logs and the backups (O6). Amounts, dates and times stay readable. "ok see you at 1830" after an Arabic message does not give HELP NOW |
| 6.2 | Live links: every link in a message; site name by the Public Suffix List; look-alike check against the official sites; shared hosts; shorteners. The reference misses `horizonbank-verify.online/login`, takes only the first link, and does not see: the same name with another ending (`horizonbank.shop`), the name in front of another site (`horizonbank.example.evil-site.com`), a name before an `@`. It also blames normal sites when the real name is short (`cnn.com`, `ibm.com`): for names of 4 letters or fewer, only an exact match counts | The golden link cases and a new test for each case above pass. `server/data/protected_brands.json` holds the team's list |
| 6.3 | Live card builder: masks once, then one card per person with their own contact facts. A test covers the facts that the golden set gives ready-made: new contact (30 days), known contact (365 days), a name like a saved contact | On the golden set it gives the same cards as the reference, apart from times and version names |
| 6.4 | The first release row, and the text-model slot with the keyword stand-in and with the reference reader of the golden set (tests only). The slot gets the card, the event before it and the open requests, and returns `s1_output`. The golden reader also hands over the ids of the golden set (rule L2) | Every decision names its release. The stand-in reads the proof-of-concept scripts |
| 6.5 | The engine, following R7: for each event and each person: card, text model, tracker, rules, save, send. One event at a time per conversation | 113 of 113 through the live engine. In the script "send the code", "are you there?", "551802", the code is found nowhere, for **both** people |
| 6.6 | Saved state, time and crashes, following R7 | Golden set with save and load between every two events: still 113 of 113. With a moved clock, warnings end when they should. Stopping the server between two steps leaves no message unchecked |
| 6.7 | Voice notes: the server side of `/v1/listener` for notes (`note.check`, `segment`, `note.done`). When a note arrives, the server gives the audio to the listener from memory. Each part of up to 30 seconds becomes one card. The real listener comes in task 7.8; until then `tools/say.py` connects as the listener and sends typed words | A scam note gives the receiver the same level as the same words typed (US-04). With no speech part, the note shows "Not checked" |
| 6.8 | Late link facts: site age (RDAP) and reputation (Safe Browsing, optional). Some endings, such as `.eg`, publish no age; then the age stays unknown | The late fact raises the warning, and an older open request is not closed by mistake (rule L4). The outgoing requests hold only a site name or the start of a hash (SEC-07) |
| 6.9 | Decisions to the phone (Appendix C): order number, time, text, links with their risk, marked words | Every decision of the golden set finds its texts in `docs/COPY.md`, and none is empty. `text` equals the output of the reference `render()` |
| 6.10 | Feedback: displayed, dismiss, already did it, false alarm, missed scam, block. Saved with ids only, `quarantined: true`, once per `client_id`, and confirmed to the user | "I already did it" gives HELP NOW |
| 6.11 | If the engine fails, the message is still delivered, and the decision says `checked: false` | Tested by breaking the engine on purpose |
| 6.12 | Connect the app: cards, pills, sound and vibration, Help now, Shield, and the push "Check this chat before you reply". **Stop for approval** | A bank scam typed on one phone warns only the other phone, within 1.5 seconds |

### Phase 7: calls

| # | Task | Done when |
|---|---|---|
| 7.1 | LiveKit rooms: one room per call, tokens made by the server, microphone only, no recording, no end-to-end encryption because the listener must hear. The server also receives LiveKit's signed messages about who joined and left | A third account cannot join |
| 7.2 | Call states and endpoints (R2), the missed-call entry and its push | Tests: busy, declined, missed, cancelled, blocked, network lost, server restarted. Every call ends in the database |
| 7.3 | The call screen with real audio, app open on both phones | A 10-minute call on Wi-Fi |
| 7.4 | Android ringing, with our own small Kotlin part: a high-priority push, the system's call notification, full screen on a locked phone, a call service. The microphone starts only after answering. Ask for the full-screen permission when Android does not give it | Rings when closed and locked on every real phone the team has, and on emulators for Android 12, 14, 15, 16 and 17. The tested phones and the brands that were not tested are written down, and what fails goes into the test-ring help |
| 7.5 | iPhone ringing, with our own small Swift part: a call push sent straight to Apple (Firebase cannot send it), shown by CallKit at once. The push is never kept for later. When the caller cancels or 45 seconds pass, the app ends the ring itself; a second push is not allowed for that | Rings on an iPhone locked for more than a minute with the app closed, and stops when the caller cancels |
| 7.6 | The notice before audio (R3) | No audio flows before both accept, checked in all rows of the table |
| 7.7 | Speaker, earpiece, Bluetooth, mute, screen off at the ear, a normal phone call coming in, network change | Checklist on both phones |
| 7.8 | The listener (Appendix C): joins hidden after both accept, gets each speaker's audio separately, 16 kHz, one channel, in memory only, no temporary files, heartbeat every 3 seconds. After 10 seconds without it, the phone shows "Not checked". It also answers `note.check` for voice notes | Stopping the listener does not end the call. A voice note goes to the listener and back. No audio file is left on its disk |
| 7.9 | Warnings in a call (R4). `tools/say.py` sends typed words as if the caller said them, first provisional and then final, because the speech model is not ready | The call scam script warns on both kinds of phone, and a corrected provisional word does not start HELP NOW |
| 7.10 | Two-phone call test on Wi-Fi and mobile data. Send the iPhone version to Apple's beta review now, because outside testers need it later. **Stop for approval** | 20 calls without a failure |

### Phase 8: privacy and security

| # | Task | Done when |
|---|---|---|
| 8.1 | Clean-up jobs: queue 30 days; cards, outputs, requests, decisions and feedback 90 days; logs 30 days | Tests with moved clocks |
| 8.2 | Delete my account, inside the app, following R9 | Nothing about that account is left, except what R9 names |
| 8.3 | Backups every night, encrypted, kept 30 days, **without the delivery queue and voice notes**, because backups may hold masked content only | A backup is restored, and accounts deleted after it are deleted again |
| 8.4 | TLS everywhere; tune the limits of task 4.1 with the numbers from the tests | Traffic check (SEC-03) |
| 8.5 | Reports about a person reach the team, and the team can suspend an account | A suspended phone shows its page; needed for the App Store as well |
| 8.6 | A private-value scan over the database, logs, backups and the listener machine, in CI and on the server | 0 found |
| 8.7 | Keys and access: the queue key is outside the database, the backups and CI, readable only by the server's own user. New key every 30 days, keys older than 60 days are destroyed. Every team command is written to `admin_actions` | Old keys are gone after a moved clock. The remaining limit is written down: whoever controls the server machine can read what is waiting in the queue |
| 8.8 | Security review of the whole code, list in `docs/SECURITY_REVIEW.md` | No open finding of high severity |

### Phase 9: the AI slots, TO BE DONE (AI)

Phases 0 to 8 do not wait for the models. The interfaces exist since task 0.6. This phase makes sure that a finished model only has to be
plugged in.

| Slot | Gives | Stand-in now | What the user sees until then | To plug the model in |
|---|---|---|---|---|
| Text model EDRAK-S1 | Requests, updates, tactics, marketing, each with a probability (contract `s1_output`) | Keyword rules | "Basic checks" in chats, dev and team only | ONNX file, tokenizer and cut-offs in a release; run the checks below |
| Speech, voice notes | Words with start, end and confidence; mean confidence; share of speech; name of the model | Typed words in dev | Voice notes "Not checked" | An adapter in `ai/`, run by the listener |
| Speech, live calls | The same, first provisional and then final (D-095) | Typed words in dev | Calls "Not checked" | The same adapter, streaming |
| Link model | Risk score of the address text | None: the look-alike, age and reputation rules still work | Links are checked by rules | Fills `lexical_risk` on the card. **The current rules do not read it**, so it also needs a new rule pack |
| Language detection | Language and confidence | Script of the letters, and a list of common English words, so that Arabic in Latin letters is not taken for English | Such messages are "Not checked" | Replace the function |
| Pattern memory (P22), learning loop, Guardian | Confirmed patterns; release checks | Tables and reports only; memory empty | Nothing | Its own work package. It reads quarantined feedback and writes releases |

| # | Task | Done when |
|---|---|---|
| 9.1 | One shared test per interface, which every stand-in and every real model must pass | All stand-ins pass; a wrong output fails |
| 9.2 | The adapter for a text model in ONNX, tried with a tiny model with random numbers | The random model runs through the whole server and passes the shared test |
| 9.3 | The adapter for a speech model in the listener, tried with a recogniser that always returns the same words | Fixed words from a real call and from a real voice note reach the engine with their times |
| 9.4 | Releases: one folder with all parts of the contract `release` (text model, tokenizer, cut-offs, rule pack, memory, recogniser, masking rules, link model). One is active. Going back is one command. Model files stay out of git and are checked by SHA-256. A new rule pack is a **new** file that must pass the golden set and the mutations; the copied one is never edited | Switching between two releases works while the server runs, and open requests are kept |
| 9.5 | `GET /v1/health` lists every slot as `real` or `stand-in`. A pilot server does not start with a stand-in text model unless the team sets a clear switch | Tested both ways |
| 9.6 | `docs/AI_PLUGIN_GUIDE.md`: steps, commands and pass lines | A team member who did not build it plugs in the random model with the guide alone |

**Checks when a model arrives:** the output fits the contract; the golden set has no broken "never" rule; the model input stays within
128 tokens; the chat warning stays within 1.5 seconds and the call warning within 3 seconds; private-value scan 0; then the Guardian checks.

### Phase 10: pilot

| # | Task | Done when |
|---|---|---|
| 10.1 | Make the server of task 5.8 ready for the pilot: a clean database, backups running, alerts, runbook | A second person sets it up again with the runbook alone |
| 10.2 | Android builds to testers (Firebase App Distribution or a Play test track). Register the app for Android developer verification, which reaches all countries during 2027; the free account type allows up to 50 phones. On Google Play: declare full-screen and calling use | Installed on 3 phones outside the team |
| 10.3 | iPhone builds to testers (TestFlight). Up to 100 team members need no review. Outside testers need the review of task 7.10 and a test account for the reviewer | Installed on 1 iPhone outside the team |
| 10.4 | Pilot data for the objectives: warning times, test actions, calls, feedback. No message text | A report script prints the inputs of O1, O4 and O5 |
| 10.5 | Load: 30 people and 5 calls at the same time | Within the time limits |
| 10.6 | The full scenario on real phones: sign up, chat, bank scam, code sent, Help now, call scam, report, delete account. **Stop for approval** | All steps pass between an Android phone and an iPhone |

## 7. The database

M6 names twelve entities, marked (M6). They stay, and the app needs more. All ids are UUIDs, except `card_id` and `slot_id`.

| Table | Main columns | Kept |
|---|---|---|
| `accounts` (M6) | `account_id`, `email` unique, `display_name`, `google_sub`, `age_confirmed_at`, `consent_at`, `consent_version`, `verified_business`, `official_domains`, `status` (active, suspended, deleting), `created_at` | While the account exists |
| `invites` | `code_hash`, `expires_at`, `used_by`, `used_at` | 90 days after use |
| `email_codes` | `email`, `code_hash`, `expires_at`, `attempts`, `used_at` | 1 day |
| `sessions` | `session_id`, `account_id`, `device_id`, `refresh_hash`, `previous_hash`, `expires_at`, `revoked_at` | 30 days |
| `devices` | `device_id`, `account_id`, `platform`, `push_token`, `voip_token`, `full_screen_ok`, `app_version`, `active` | While active |
| `contacts` (M6) | `contact_id`, `owner_account_id`, `contact_account_id`, `saved_name` (empty = not saved), `first_message_at`; one row per owner and contact | While the account exists |
| `blocks` | `blocker_id`, `blocked_id`, `created_at` | Until unblocked |
| `conversations` (M6) | `conversation_id`, `account_a_id`, `account_b_id`, `last_seq`, `created_at`; one per pair, a < b | While both accounts exist |
| `conversation_members` | `conversation_id` + `account_id`, `delivered_seq`, `read_seq` | Same |
| `events` | `event_id`, `conversation_id`, `seq`, `channel`, `sender_account_id`, `client_id`, `call_id`, `note_id`, `part`, `occurred_at`, `received_at`, `analysed_at`, `dropped`. **No text.** Unique: conversation + `seq`, sender + `client_id` + `part` | 90 days |
| `delivery_queue` (M6 QUEUED_MESSAGE) | `item_id`, `recipient_account_id`, `position`, `event_id`, `kind`, `payload` (encrypted), `key_id`, `delivered_at`, `expires_at` | Until delivered and analysed, 30 days at most |
| `voice_notes` | `note_id`, `event_id`, `file_ref` (encrypted file), `duration_s`, `sha256`, `received_at`, `expires_at` | Same as the queue |
| `calls` | `call_id`, `conversation_id`, `client_id`, `caller_id`, `callee_id`, `state`, `notice_caller_at`, `notice_callee_at`, `connected_at`, `ended_at`, `end_reason`, `unchecked_s` | 90 days |
| `cards` (M6) | `card_id` + `revision`, `event_id`, `conversation_id`, `viewer_account_id`, `body` (JSON, masked), `places` (where links and marked words are: numbers only) | 90 days |
| `s1_outputs` (M6) | `card_id` + `revision`, `release_id`, `body` (with the raw probabilities) | 90 days |
| `slots` (M6) | `conversation_id` + **`viewer_account_id`** + `slot_id`, `action`, `object_type`, `status`, `level`, `body` | 90 days after it closed |
| `decisions` (M6) | `card_id` + `revision`, `conversation_id`, `viewer_account_id`, `decision_seq`, `decided_at`, `release_id`, `level`, `checked`, `body`, `displayed_at` | 90 days |
| `engine_states` | `conversation_id` + `viewer_account_id`, `state` (JSON, masked), `version`, `next_end_at` | 90 days after the last event |
| `feedback` (M6) | `feedback_id`, `client_id`, `viewer_account_id`, `card_id`, `revision`, `slot_id`, `kind`, `at`, `quarantined` | 90 days |
| `account_reports` | `report_id`, `client_id`, `reporter_id`, `reported_id`, `conversation_id`, `event_id`, `kind`, `reason` (from a fixed list, no free text), `status`, `at` | 90 days after closing |
| `sandbox_actions` | `client_id`, `account_id`, `conversation_id`, `kind`, `at`. **Never the value** | Until the pilot report |
| `deleted_accounts` | A keyed hash of the account id, `done_at` | 30 days, to repeat a deletion after a restore |
| `admin_actions` | `member`, `command`, `target_hash` (a keyed hash of the id), `at` | 1 year |
| `releases` (M6) | `release_id`, `parent_release_id`, `components`, `guardian_result`, `active` | Project lifetime |
| `patterns`, `memory_entries` (M6) | As in M6. **TO BE DONE (AI)** | Until retired |

**A correction to M6:** the key of SLOT is conversation + slot. Each of the two people has their own requests, so two rows would clash.
The key needs the viewer as well. `card_id` also carries the viewer.

Names can appear inside `cards` and `decisions` (a claimed company, a saved contact). They are deleted with the rows.

## 8. Rules for the hard parts

### R1. Accounts and tokens

- Email sign-in: a 6-digit code, valid 10 minutes, 5 tries. No passwords.
- Codes, invites and refresh tokens are stored only as keyed hashes (HMAC). A plain hash of 6 digits can be guessed in seconds.
- The same verified email is the same account, whether it came from Google or from a code.
- Access token 15 minutes. Refresh token 30 days, used once. If the answer was lost, the old one works for 60 more seconds; after that,
  using an old one signs the account out.
- One active phone per account, because history lives on the phone and the server deletes what it delivered.

### R2. Call states

`ringing → answered → connecting → connected → ended`. The caller accepts the notice before the ringing starts, the other person after
answering. Only then do both states become `connecting`, and each phone asks for its LiveKit token.

End reasons: `hung_up`, `declined`, `notice_declined`, `missed`, `busy`, `cancelled`, `failed`. Ringing stops after 45 seconds. A call to
someone who blocked the caller ends as `missed`, so the block stays unknown.

A call always gets an end: from a phone, from LiveKit's message, from a timeout, or when the server starts and finds an old open call.

### R3. The call notice

Text: "EDRAK checks this call for scams. The audio is not recorded." While no speech model is active, the text is "This call is not checked
for scams.", with one button, "Continue". The spoken notice also has these two versions, and the app plays the one that is true.

| Case | What happens |
|---|---|
| App on the screen (both phones) | A sheet with the text, "Accept" and "Decline". Decline ends the call |
| Android, locked | The ring screen already shows the text. The sheet shows over the lock screen after answering |
| **iPhone, answered while EDRAK is not on the screen** (locked, or another app open) | Apple shows its own call screen and ours cannot appear. EDRAK plays the spoken notice to that person. The microphone and the listener stay off until it ends. Hanging up means no (Q7) |
| After a reconnect | The text shows again for a few seconds. No tap is needed |

The user also agrees once, clearly, to call checking during sign-up (task 2.12). Apple's rule 2.5.14 asks for this.

### R4. A warning during a call

| Phone state | Android | iPhone |
|---|---|---|
| App on the screen | Card, vibration, tone in the earpiece | The same |
| Another app open | Notification with sound, vibration, tone | The same |
| Locked | Full-screen card over the lock screen. If Android refuses it: notification, vibration, tone | **No full-screen card is possible.** A time-sensitive notification, vibration and tone. The card waits inside the app |

The tone is played by the native call part, inside the call's own audio, so it does not disturb the call. On iPhone, vibration while the
microphone is on must be allowed with `setAllowHapticsAndSystemSoundsDuringRecording`. Both are checked in tasks 1.9 and 3.8. Voice notes
cannot be recorded or played while a call is running.

NFR-U03 asks for a full-screen card, so on a locked iPhone it is met only by sound and vibration. The report must say this openly.

### R5. Push

A push holds only ids and one fixed line: "New message", "Check this chat before you reply", "Missed call" or "EDRAK call". A call push also
holds the short `ring_token` of Appendix C. The app fetches names and texts itself. When an iPhone rings, it shows "EDRAK call" first and changes it to the name as soon as the app has read it from the
phone.

### R6. Time

Warning delays are measured with the server's clock. The phone and the listener learn the difference between their clock and the server's
when they connect, and correct their times with it.

### R7. The live engine

The copied rules were run in live conditions on 24 December. These problems showed, and the engine around the rules must prevent them. Each
rule gets its own test.

| # | Rule | What happens without it |
|---|---|---|
| L1 | Mask each event **once**, in the context of its sender: the other person's last message and the secrets still asked from the sender. Both people's cards get this same masked text | The code "551802" was masked for the victim but stored raw on the asker's side |
| L2 | The tracker needs an id for every request and update. The engine makes one when the reader gives none. The golden reader gives the ids of the golden set, because the copied check looks for them. A test checks that no request is lost | A real model gives no ids. The tracker then drops every request silently, and WARN became CAUTION |
| L3 | The cut-offs of the release are applied to requests, updates, mentions, tactics and marketing, before the tracker and the rules. What passes is given to the rules as certain (they compare with a fixed 0.5). The raw probabilities are stored | The tracker opens a request for everything, also at a very low probability |
| L4 | A late fact, such as the site age, runs only the rules again, not the text model, unless the masked text changed. The list of pressure signs and the list of handed-over secrets (P21) are put back afterwards, so a late fact never starts HELP NOW. A revision gets no new `seq` | An old message became "the latest request", and "done" closed the wrong requests. A late fact about an old booking code gave HELP NOW |
| L5 | Things end by time: HELP NOW after 48 hours, an idle request after 14 days. The server stores the next end time per conversation and person. At that time it runs the tracker **and** the rules with an empty event: its own card id, from the other person, `text.source` is `none`, no links, model not run. The decision is saved under the last card with the next revision number, without sound, and sent. The tracker, not the rules, ends an idle request; the engine then takes that request out of the tracker. Opening a chat does the same check first | Nothing ends until somebody writes. A quiet chat keeps its warning for ever, and a request came back to life after 40 days |
| L6 | Card, output, requests, decision, state and queue row are saved in one transaction, which also sets `analysed_at`. When the server starts, it runs all events without `analysed_at` again, in order | After a crash a message stays unchecked but looks clean |
| L7 | The saved state is kept small: links older than 24 hours that belong to no open request go, requests closed more than 90 days ago go, and `history` keeps only its last entry | 2,000 quiet messages gave a state of 105 kB, written again for each message, with data older than 90 days |
| L8 | `call_started` is given to the engine when the call is connected, and `call_ended` for every end of R2 | After a lost call, a chat warning an hour later asked for a full-screen call card |
| L9 | One card per `segment_id`: each provisional text and the final text are its revisions. Provisional speech may raise the level, and then the sound and the full-screen card come with it; the final one is silent. It never closes a request and never starts HELP NOW from a heard code; only final text does. Stored are the final card and those provisional ones that changed the level | A word that was heard wrongly would start 48 hours of HELP NOW |
| L10 | The pressure signs (`o_run`) are a set: save as a list, read back as a set | The first message after a restart fails |

### R8. Blocking

- A message from a blocked person is answered with a normal `accepted`, marked `dropped`, and never delivered or checked. The sender
  still gets a plain decision for it (SAFE, `checked: true`), as for any own message, so the blocked person sees no difference.
- Items of that person that still wait in the queue are removed.
- The warnings, open requests and Help now of the chat stay.
- `PUT /blocks` also writes the feedback row `block_contact` when it comes from a warning.
- The chat box is replaced by "You blocked {name}." and "Unblock".

### R9. Deleting an account

1. At once: status `deleting`, all phones signed out, no more pushes.
2. Within 7 days a job deletes, in this order: feedback, decisions, outputs, requests, cards and engine states of all its conversations (**for
   both people**); queue items in both directions and voice-note files; events; calls; conversations; other people's contact and block rows;
   reports; test actions; devices, sessions and invites; the account.
3. The same job removes the account from pilot exports, research copies and memory entries.
4. The other person's phone gets `contact.gone`. Their own chat history stays on their phone, with "This account was deleted".
5. A keyed hash of the account id stays for 30 days, only to repeat the deletion if a backup is restored. The log of team commands keeps such a hash too.
6. After the job, the email is free again. Joining again needs a new invite.

### R10. What the app may show

| Place | Rule |
|---|---|
| Shield headline | "Protection is on" only when chats, voice notes and calls are all checked by real models. "Some checks are off" when one is not. "Protection is off" when none is, or when the server cannot be reached |
| Shield rows | "On", "Basic checks" (keyword stand-in), or "Not checked" |
| Call status | "Protected" only while the listener is there with a real speech model. Otherwise "Not checked" |
| Under a message | "Not checked" when the decision says so, or when no decision came within 10 seconds (30 for a voice note). A later decision replaces it |
| Under a name | "Verified" for a verified business. "Not verified" when the name claims a protected company (`unverified_brand_claim`). "Uses {name}'s name" for `name_matches_saved_contact`. "Not in your contacts" for others who are not saved |
| Avatar | A dashed edge means the person is not saved |
| Dot on Shield | A warning that was not seen yet. Opening Shield clears it |
| "Looks like a code" | A request for a code, PIN, access ID or card is open at CAUTION or above, and the text holds 4 to 19 digits in a row, without counting spaces and dashes. The phone decides this itself |
| Help now ticks | Kept on the phone |

## 9. Decisions this plan makes

Copy these into `docs/DECISIONS.md` in task 0.4.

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

**Documents to update after the team agrees**

| Document | What |
|---|---|
| Design | A1 (Flutter; the call card has "End call" and "I shared it" instead of "Call the official number"; the public server); A2 (AD-9); A13; §9.1 (missed events come from the queue, not by `seq`); §9.4 (Q7); §9.6 (locked iPhone); the fixes L1 to L10 |
| M6 | Component C-01, the technology table, the external services list (email, Firebase, Apple), the deployment row, the SLOT key |
| SRS | NFR-U03 on iPhone; FR-15, US-06 and UC-03 step 3 (they follow a link to its end, while the design never opens links); FR-09 and FR-14 (no part in the design) |

## 10. Risks

| Risk | What we do |
|---|---|
| Ringing on a locked iPhone fails with Flutter | Task 3.8 tests it before the server work. The fallback is in section 2 |
| No Apple account or no iPhone | Android continues. The iPhone stays at the simulator, and the report says so |
| Phone makers stop the app in the background, so it does not ring | Test ring and help per brand (task 2.13), tests on several brands (task 7.4) |
| A model arrives late | Everything runs with stand-ins, and the app says "Basic checks" or "Not checked" |
| A private value is stored raw | One masking per event, masking tests, the scan in CI, encrypted queue, backups without the queue |
| Call audio blocked by a network | LiveKit's relay (TURN) on the public server |
| Calls or the pilot are not allowed in Egypt (A14.8 is open) | The pilot runs with chat, voice notes and links. Calls are tested by the team |
| Apple's review of the test version takes time or is refused | It is sent early, in task 7.10 |
| Packages change | Versions are locked. Updates get their own pull request |

---

## Appendix A. The repository tree

Task 0.2 creates the first two levels. The rest shows where later files go.

```
/
├─ CLAUDE.md                     rules for Claude sessions
├─ README.md                     what it is, how to run it
├─ .env.example  .gitignore  .gitattributes  .editorconfig
├─ pyproject.toml  uv.lock       Python workspace (ai, server, listener)
├─ .github/
│  ├─ workflows/                 app.yml  server.yml  contracts.yml  secrets.yml  ios.yml  goldens.yml
│  └─ pull_request_template.md
├─ docs/
│  ├─ PLAN.md                    this file
│  ├─ PROGRESS.md                one line per finished task
│  ├─ DECISIONS.md               what was decided and why
│  ├─ COPY.md                    every text the user sees (starts as Appendix E)
│  ├─ RUNBOOK.md                 run, deploy, back up, restore, team commands
│  ├─ AI_PLUGIN_GUIDE.md         how to add a model (task 9.6)
│  ├─ SECURITY_REVIEW.md         findings (task 8.8)
│  ├─ ui_states.md               checklist (task 3.1)
│  └─ reference/                 EDRAK_DESIGN.md, PHONE_API_poc.md, poc/ (copies, read only)
├─ design/ui_handoff/            README, tokens.json, wallpaper_tile.svg, fonts/, screens/, html/, source/, options/
├─ contracts/
│  ├─ edrak_contracts.schema.json     v1.2, copied, unchanged
│  ├─ phone_protocol.schema.json      app <-> server (task 1.7)
│  ├─ listener_protocol.schema.json   listener <-> server (task 1.7)
│  ├─ fixtures/                       one example per message; poc/ holds four copied decisions
│  ├─ golden/EDRAK_golden_v0.json     copied, unchanged
│  └─ SOURCE.md                       where each copy came from, with SHA-256
├─ app/                          Flutter
│  ├─ config/                    dev.json  pilot.json
│  ├─ lib/
│  │  ├─ main.dart  app.dart  router.dart  config.dart
│  │  ├─ design/                 tokens, theme, motion, icons, wallpaper, widgets/
│  │  ├─ features/               welcome  auth  onboarding  chats  chat  voice_note  calls  call
│  │  │                          protection  help_now  shield  contacts  profile  report  sandbox  system  gallery
│  │  ├─ data/                   models/  repositories/ (interfaces)  fake/  remote/  local/  outbox/
│  │  └─ platform/               calling, push, audio route, vibration, permissions
│  ├─ packages/edrak_calls/      our own Flutter plugin: Kotlin and Swift parts for ringing, call audio, tone, vibration
│  ├─ assets/                    fonts/  icons/  sounds/
│  ├─ test/                      unit/  widget/  goldens/  protocol/
│  ├─ integration_test/
│  └─ android/  ios/
├─ ai/
│  ├─ edrak_ai/                  interfaces.py  registry.py  standins/  models/ (TO BE DONE)
│  └─ tests/
├─ server/
│  ├─ src/edrak_server/
│  │  ├─ main.py  config.py  logging.py  worker.py  cli.py
│  │  ├─ api/                    auth  me  contacts  blocks  conversations  notes  calls  reports  sandbox  config  health
│  │  ├─ ws/                     gateway  protocol  connections  listener
│  │  ├─ db/                     models  session
│  │  ├─ services/               queue  crypto  push_fcm  push_apns  email  livekit  retention  deletion  releases
│  │  └─ engine/                 reference/ (copied)  masking  links  card_builder  session  state  clock  phone_view
│  ├─ data/protected_brands.json
│  ├─ migrations/
│  └─ tests/                     unit/  golden/  integration/  privacy/
├─ listener/
│  ├─ src/edrak_listener/        main  room  audio  segments
│  └─ tests/
├─ infra/                        docker-compose.dev.yml  docker-compose.pilot.yml  caddy/  livekit/  backup/
└─ tools/                        check_tree.py  check_copies.py  scan_private.py  say.py (typed words as speech, dev only)
```

## Appendix B. CLAUDE.md for the main repository

```markdown
# EDRAK app

Chat and calling app for Android and iPhone that warns people when a conversation turns into a risky request.
Before any work read: docs/PLAN.md (sections 1, 5, the phase you are in, and the parts its task names),
docs/PROGRESS.md, docs/DECISIONS.md.

## How to work
- Do one task of docs/PLAN.md at a time, in order, on its own branch (phase 0 is one branch).
  Do not start the next task in the same branch.
- A task is finished when its "Done when" check has been run and passes. Write the result in docs/PROGRESS.md.
- If a task waits for something from the team (plan, table 3B), write it in docs/PROGRESS.md and go on with the next one.
- Stop where the plan says "Stop for approval" and show pictures or a build.
- If the plan is wrong or a package behaves differently, stop, write it in docs/DECISIONS.md, and ask.
- Ask before you push or merge.

## Rules that never break
- One Flutter code base for Android and iPhone. Native code only in app/packages/edrak_calls, app/android and app/ios.
- Never store or log raw message content: text, codes, cards, PINs, ID numbers, or emails inside a message. Mask first.
- Account emails and push addresses live only in their own tables. Never log them. UUIDs may be logged.
- EDRAK never opens, fetches or previews a link from a message.
- Warnings go only to the protected person.
- Never show "Protected" when a part is not checking. Plan, rule R10.
- Files listed in contracts/SOURCE.md are copies. Do not edit them.
- Colours, sizes and motion come only from app/lib/design. Dark only. The look is approved: do not redesign it.
- User texts come only from docs/COPY.md. A new text goes there first and is approved at the next stop.
  One exception: the full reason in the details sheet comes from the server (field `text`).
  No text is written by a language model while the app runs.
- AI models plug in only through ai/edrak_ai/interfaces.py.
- Secrets only in .env and CI secrets. Never commit data sets, model files, Firebase files or personal data.

## Commands
Fill this in during tasks 0.5 to 0.8: run the app, run the server, run all tests, build Android, start services.
```

## Appendix C. The protocols, version 1

All paths start with `/v1`. Times are UTC, in seconds. Errors have one shape: `{"error": {"code": "...", "retry_after_s": 0}}`. Requests that
create something carry a `client_id`; the same `client_id` again gives the same answer and creates nothing.

**REST**

| Method and path | Sends | Gets |
|---|---|---|
| `POST /auth/email/start` | `email` | Always the same answer |
| `POST /auth/email/verify` | `email`, `code`, `invite` (new account), `device` | `access`, `refresh`, `account_id`, `is_new`. Errors: `code_wrong`, `code_expired`, `too_many_tries`, `invite_needed`, `invite_wrong` |
| `POST /auth/google` | `id_token`, `invite`, `device` | The same |
| `POST /auth/refresh`, `POST /auth/logout` | `refresh` | New tokens; nothing |
| `GET /me`, `PATCH /me`, `DELETE /me` | `display_name` | Profile; `status` |
| `POST /me/consent` | `version`, `age_ok`, `accepted` | Profile |
| `PUT /me/device` | `push_token`, `voip_token`, `full_screen_ok` | Nothing |
| `GET /contacts` | | List of `account_id`, `display_name`, `saved_name`, `verified_business`, `official_domains`, `blocked`, `conversation_id` |
| `POST /contacts/find` | `email` (in the body, never in the address) | `account_id`, `display_name`, `verified_business`, or `not_found` |
| `POST /contacts`, `PATCH /contacts/{account_id}`, `DELETE /contacts/{account_id}` | `account_id`, `saved_name` | The contact |
| `PUT /blocks/{account_id}`, `DELETE /blocks/{account_id}` | `card_id`, `revision` if it comes from a warning | Nothing |
| `GET /conversations`, `POST /conversations` | `account_id` | `conversation_id`, both `up to` numbers |
| `GET /conversations/{id}/protection` | | The newest decision item, after the time check of rule L5 |
| `POST /notes` | `client_id`, `conversation_id`, `duration_s`, `sha256`, the audio | `event_id`, `seq`, `note_id` |
| `GET /notes/{id}/audio`, `POST /notes/{id}/received` | | The audio. After `received`, the server deletes the file as soon as the note is analysed |
| `POST /calls` | `client_id`, `conversation_id`, `notice_ok` | `call_id`, `state` |
| `POST /calls/{id}/answer`, `/decline`, `/cancel`, `/end` | | `state` |
| `POST /calls/{id}/notice` | `accept` | `state` |
| `POST /calls/{id}/join` | | `livekit_url`, `livekit_token`, only in the states `connecting` and `connected` |
| `GET /calls/{id}` | | `state`, `end_reason`, `other_account_id` |
| `POST /reports` | `client_id`, `kind` (`person`, `missed_scam`), `conversation_id`, `event_id`, `account_id`, `reason` (`scam`, `fake_identity`, `abuse`, `other`) | `report_id` |
| `POST /sandbox/actions` | `client_id`, `conversation_id`, `kind` (`test_payment`, `test_code`) | Pilot only |
| `GET /config` | | `min_app_version`, `protocol`, and per part (chats, links, voice notes, calls) `on`, `basic` or `off` |
| `GET /health` | | Server state and the slots of phase 9 |

`device` is `device_id`, `platform`, `app_version`. All requests except sign-in, `/config` and `/health` need the access token in the header.

A closed iPhone that gets a call push may not have a valid token ready. The call push therefore holds a short `ring_token`, which can only
read the state of this one call (`GET /calls/{id}`) and decline it (`/decline`).

**WebSocket `/v1/ws`, phone to server**

| Type | Fields |
|---|---|
| `hello` | `token`, `device_id`, `app_version`, `protocol` (first message, within 5 seconds) |
| `message.send` | `client_id`, `conversation_id`, `text` (up to 4,000 characters) |
| `ack` | `item_ids`, sent only after the phone saved them |
| `read` | `conversation_id`, `up_to_seq` |
| `typing` | `conversation_id`, `on` |
| `feedback` | `client_id`, `card_id`, `revision`, `slot_id`, `kind` (as in contract I8), `at` |
| `ping` | |

**WebSocket, server to phone**

| Type | Fields |
|---|---|
| `ready` | `account_id`, `server_time`; then every waiting item, then the current `status` of every chat |
| `accepted` | `client_id`, `event_id`, `seq`, `at` |
| `rejected` | `client_id`, `code`: `too_long`, `not_your_chat`, `account_gone`, `suspended`, `slow_down`, `bad_request` |
| `item`, kind `message` | `item_id`, `event_id`, `conversation_id`, `seq`, `from`, `channel`, `text` or `note` (`note_id`, `duration_s`), `sent_at` |
| `item`, kind `decision` | `item_id`, `conversation_id`, `event_id`, `note_id` and `part` (voice notes), `card_id`, `revision`, `decision_seq`, `decided_at`, `level`, `checked`, `reason`, `help`, `ui`, `slots`, `text`, `links`, `marks` |
| `item`, kind `call` | `item_id`, `call_id`, `conversation_id`, `from`, `started_at`, `duration_s`, `end_reason`, `warned`. One for each finished call |
| `item`, kind `contact.gone` | `item_id`, `account_id` |
| `status` | `conversation_id`, `delivered_up_to`, `read_up_to` |
| `typing` | `conversation_id`, `on` |
| `call` | `call_id`, `conversation_id`, `state`, `checked`, `end_reason` |
| `feedback.saved` | `client_id` |
| `parts` | The same list as `/config`, when a part starts or stops checking |
| `signed_out` | `why`: `other_phone`, `suspended`, `deleted`, `expired` |
| `pong`, `error` | |

A missed scam goes through `feedback` (`report_missed_scam`) when the message has a `card_id`. `POST /reports` with `missed_scam` is only for a
message that never got a decision.

Rules for decisions on the phone:

- Every checked message gives one decision to each of the two people, also when the level is SAFE. So the phone always knows the `card_id` for a
  report, and a missing decision means "Not checked".
- The level, reason, help and requests of a chat come from the highest `decision_seq`. The fields `checked`, `links` and `marks` belong to the
  message named by `event_id`.
- Sound and vibration only if the decision is the newest of its chat, says so in `ui`, is at WARN or above, and is younger than 30 seconds.
  A full-screen call card only for a call that is running on this phone.
- When something ends by time, the server sends a new decision (rule L5). The phone ends nothing itself.
- A decision made by time or by feedback has no `checked`, `links` or `marks`. The phone keeps the ones it has for that message.
- `level`, `reason`, `help`, `ui` and `slots` are copied from the decision contract (I7). `text` is the full sentence of the reference function
  `render()`, for the details sheet. The list `rules` is sent only when the server setting for development is on.
- `links` is a list of `event_id`, `start`, `end`, `site`, `risk`. `marks` is a list of `event_id` with `start`, `end` for text, or `from_s`,
  `to_s` for a voice note, counted from the start of the note; it comes from the cue words of the asked object and may be empty.
- `start` and `end` count UTF-16 units of the original text, as Dart does, and are worked out before masking. Python counts differently, so a
  test uses a text with an emoji. The server keeps these numbers in `cards.places`, so a later decision about the same message can send them again.
- Each part of a voice note has its own decision. A note shows "Not checked" when one of its parts is not checked.
- The phone ignores fields it does not know. A breaking change raises `protocol`.

**Listener, `/v1/listener` (WebSocket, TLS)**

| Direction | Type | Fields |
|---|---|---|
| Listener | `hello` | `service_token`, `listener_id`, `recogniser`, `live`, `notes` (what it can do) |
| Server | `ready` | `server_time` |
| Server | `call.join` | `call_id`, `livekit_url`, `token` (hidden, listen only, this room only), `speakers` (LiveKit name to `account_id`) |
| Server | `call.leave` | `call_id` |
| Server | `note.check` | `note_id`, `event_id`, then the audio in memory |
| Listener | `segment` | `call_id` or `note_id`, `speaker`, `segment_id`, `part`, `final`, `words` (`w`, `start_s`, `end_s`, `conf`), `mean_conf`, `speech_ratio`, `recogniser`, `start_at`, `end_at` |
| Listener | `note.done` | `note_id`, `parts`, or `failed` |
| Listener | `heartbeat` | `calls`, `clock`, every 3 seconds |

The LiveKit key stays on the server. The listener gets one token per call. What the listener sends is raw text, so it is masked first thing on the
server, and the listener never writes it to a file or a log.

## Appendix D. Packages, checked on 24 December 2026

| Part | Package and version |
|---|---|
| App | Flutter 3.50.4 (Dart 3.14.4), `livekit_client` 2.16.0, `firebase_core` 5.3.0, `firebase_messaging` 17.2.0, `flutter_local_notifications` 23.2.0, `flutter_riverpod` 3.5.0, `go_router` 18.2.1, `drift` 2.36.0 with `sqlite3` 3.9.4, `flutter_secure_storage` 11.2.0, `shared_preferences` 2.5.6, `path_provider` 2.1.7, `web_socket_channel` 3.0.3, `dio` 5.11.1, `uuid` 4.7.0, `record` 7.2.0, `just_audio` 0.10.6, `permission_handler` 13.1.1, `google_sign_in` 7.2.0, `flutter_svg` 2.6.0, `url_launcher` 6.3.3, `package_info_plus` 10.2.2, `json_annotation` 4.12.0 |
| App, for development | `build_runner` 2.17.2, `drift_dev` 2.36.0, `json_serializable` 6.15.2, `alchemist` 0.15.0 (picture tests), `patrol` 4.12.0 |
| Server | Python 3.12, `fastapi` 0.168.4, `uvicorn` 0.58.0, `websockets` 17.4, `python-multipart` 0.0.37, `sqlalchemy` 2.1.10, `alembic` 1.20.1, `asyncpg` 0.32.0, `pydantic` 2.14.4, `livekit-api` 2.1.0, `firebase-admin` 7.8.0, `httpx` 0.28.1 with `h2` 4.4.1 (Apple push needs HTTP/2), `pyjwt` 2.15.1, `cryptography` 51.0.1, `google-auth` 2.63.7, `publicsuffixlist` 1.1.2.20261224, `phonenumbers` 9.0.46, `jsonschema` 4.26.0 |
| AI package | `onnxruntime` 1.32.0, `tokenizers` 1.0.1, `numpy` 2.5.5 |
| Listener | `livekit` 1.4.0, `websockets` 17.4 |
| Development | `uv` 0.14.0, `pytest` 9.2.0, `ruff` 0.17.8, `onnx` 1.24.0 |
| Services | PostgreSQL 18, LiveKit server 1.14.1, Caddy 2, Mailpit 1.35.1 (development only) |

- Encryption of the phone database: in `app/pubspec.yaml`, under `hooks: user_defines: sqlite3:`, set `source: sqlite3mc`. If the encrypted library
  is missing, Dart can fall back to a plain one without an error. That is why `PRAGMA cipher` is checked in 0.5, 3.7 and at every start.
- Do not use `sqlcipher_flutter_libs` or `sqlite3_flutter_libs`: both have ended.
- The versions were read from the package sites. Whether they install together is checked for the first time in tasks 0.5 and 0.6, and the lock
  files then fix them.

## Appendix E. Copy table

This becomes `docs/COPY.md` in task 0.4, and from then on that file is the one to change. The server sends a template and facts; the phone
turns them into these texts. Every warning has a reason and a safe next step (NFR-U01). `{name}` is the claimed company or the saved name.
A star (*) marks a text that differs a little from the approved picture, for safety (Q11).

| Template from the server | Where the texts are |
|---|---|
| `warn:request` | E.1 and E.2: the warning card |
| `caution:...` | E.3: the pill |
| `help_now:done_request`, `help_now:handed_over`, with `help_now:steps` | E.4: the Help now page. For `handed_over` the objects are in `facts.objects` |

### E.1 Texts by object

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

### E.2 Lines that depend on the facts

**Link line**, the first that fits:

| Fact | Text |
|---|---|
| `lookalike_of` | It copies {site}. |
| `domain_age_days` below 30 | The site is {n} days old. |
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

### E.3 CAUTION pill (up to two lines)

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

### E.4 HELP NOW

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

### E.5 Other texts on the approved screens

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

### E.6 New texts, proposed

They are approved together with their screens at the stop after task 2.22.

| Place | Text |
|---|---|
| Message state | Sending / Not sent. Try again / Not checked |
| After a block | You blocked {name}. / Unblock |
| Deleted account | This account was deleted. |
| Empty Chats | No chats yet. Start one. |
| Empty Calls | No calls yet. |
| Empty Shield | No warnings. Good. |
| Offline | No connection. Messages wait here. |
| Email sign-in | Your email / Send code / Enter the 6 digits we sent to {email} / Send again |
| Sign-in errors | Wrong code. {n} tries left. / This code is too old. Send a new one. / Too many tries. Wait {n} minutes. |
| Invite | Enter your invite code / This invite does not work. |
| Consent | Text from the privacy owner / I am 18 or older / I agree / Not now |
| Contact search | No EDRAK account with this email |
| Permissions | Notifications, so calls can ring / Microphone, for calls and voice notes / Full-screen calls, so a locked phone can ring / Test ring |
| Call notice | EDRAK checks this call for scams. The audio is not recorded. / Accept / Decline |
| Call notice, no speech model | This call is not checked for scams. / Continue |
| Call | Calling / Ringing / Connecting / Reconnecting / Busy / No answer / Declined / Call ended |
| Link sheet | {site} / New or hidden site / Copies {site} / Not checked yet / No risk found / Copy / Open |
| Details sheet | Not a scam / Report / Thanks. Saved. |
| Report | Report a scam / Report {name} / It's a scam / Fake identity / Abuse / Something else / Send |
| System pages | Update EDRAK to go on / You signed in on another phone / This account is suspended / Your account was deleted |
| Push | New message / Check this chat before you reply / Missed call / EDRAK call |
| Delete account | Delete my account / This deletes your account and its data within 7 days. Chats on other people's phones stay. / Delete / Cancel |

"No risk found" is used instead of "Safe": EDRAK never says that a link is safe.

## Appendix F. Files to copy in task 0.3

From `edrak-grad-research/`, commit `1d33944`. The hash is the start of the SHA-256 of the file as `git show` gives it.

| Source, inside `opus_research/` | Target | Hash |
|---|---|---|
| `stages/contracts/EDRAK_CONTRACTS_v1.schema.json` | `contracts/edrak_contracts.schema.json` | `b73f3d20febd4d57` |
| `stages/golden/EDRAK_golden_v0.json` | `contracts/golden/EDRAK_golden_v0.json` | `4df0b1fbfd56fb28` |
| `tools/edrak_floor.py` | `server/src/edrak_server/engine/reference/edrak_floor.py` | `adb98a17b0b174a8` |
| `tools/floor_mutations.py` | `server/src/edrak_server/engine/reference/floor_mutations.py` | `735f1a80c19429b9` |
| `poc/links.py` | `server/src/edrak_server/engine/reference/links_poc.py` | `13ae7f5075a99f16` |
| `poc/stub_s1.py` | `ai/edrak_ai/standins/stub_s1.py` | `5e3b1b328fb72eb5` |
| `poc/pipeline.py` | `docs/reference/poc/pipeline.py` | `aa6538171534c858` |
| `poc/store.py` | `docs/reference/poc/store.py` | `d244febdb9b91883` |
| `poc/test_poc.py` | `docs/reference/poc/test_poc.py` | `628a25f19736ca58` |
| `poc/PHONE_API.md` | `docs/reference/PHONE_API_poc.md` | `d3f5af60c43a1a1d` |
| `poc/examples/decision_caution.json` | `contracts/fixtures/poc/decision_caution.json` | `13a8d7705b8768c0` |
| `poc/examples/decision_warn.json` | `contracts/fixtures/poc/decision_warn.json` | `8103c48083e01676` |
| `poc/examples/decision_warn_in_call.json` | `contracts/fixtures/poc/decision_warn_in_call.json` | `f1cb9559ce85095b` |
| `poc/examples/decision_help_now.json` | `contracts/fixtures/poc/decision_help_now.json` | `ea801e3a298e51c1` |
| `final_handbooks/EDRAK_DESIGN.md` | `docs/reference/EDRAK_DESIGN.md` | `c1957711db479137` |

These two are not in that commit. Copy them from the working folder `opus_research/app_plan/`:

| Source | Target |
|---|---|
| `ui_handoff/` (whole folder) | `design/ui_handoff/` |
| `EDRAK_APP_PLAN.md` | `docs/PLAN.md`. It may change later, so it has no hash in `SOURCE.md` |

Never copy data sets, model files, test sets, notebooks or the M6 folder.

## Appendix G. First message to Claude in the main repository

```
Read the plan at <path to EDRAK_APP_PLAN.md> from start to end. Then do Phase 0 only (tasks 0.1 to 0.10), in order.
The research repository is at <path to edrak-grad-research>; copy only the files listed in Appendix F, and change nothing there.
Use the defaults of section 3 unless I change one. Run every "Done when" check and show me the results.
Do not start Phase 1, and ask me before you push.
```

## Appendix H. Requirements and the tasks that cover them

| Requirement (SRS) | Tasks |
|---|---|
| FR-01 accounts | 2.1, 2.12, 4.3 to 4.6 |
| FR-02 chat | 2.3, 2.4, 5.1 to 5.5 |
| FR-03 voice notes | 2.19, 5.6 |
| FR-04 calls | 2.7, 2.8, 2.17, 7.1 to 7.7 |
| FR-05 new contact | 4.7, 6.3 |
| FR-06, SEC-01 masking | 6.1, 6.5, 8.6 |
| FR-07, SEC-07 links | 6.2, 6.8 |
| FR-08 speech to text | 6.7, 7.8, 9.3, then the speech model (AI) |
| FR-10, FR-11, FR-12 requests, stance, tactics | 6.4, 9.2, then the text model (AI) |
| FR-13 open requests | 6.5, 6.6 |
| FR-15 link check | 6.2, 6.8; without following the link |
| FR-16 warning level | 6.5 |
| FR-17, NFR-U01, NFR-U02 warnings in chat | 2.5, 2.18, 6.9, 6.12 |
| FR-18, NFR-P01, NFR-U03 warnings in calls | 2.9, 7.9 |
| FR-19 HELP NOW | 2.10, 6.12 |
| FR-20 feedback | 2.18, 2.20, 6.10 |
| FR-21, FR-22, SEC-06 learning loop, Guardian | 9.4 prepares the releases; the rest is AI |
| FR-09, FR-14 | Not planned (section 1) |
| NFR-P02, NFR-P03, NFR-P04 model quality and hardware | AI; the checks at the end of phase 9 |
| NFR-U04 pilot tasks | 2.21, 10.4, 10.6 |
| SEC-02 raw data of development | Research repository; Appendix F copies no data |
| SEC-03 TLS | 5.8, 8.4 |
| SEC-04 access | 4.7, 7.1, 8.7 |
| SEC-05 data sharing | Section 4 lists every outside service |

## Appendix I. Sources

Read on 24 December 2026.

- Flutter: [releases](https://docs.flutter.dev/release/archive), [supported platforms](https://docs.flutter.dev/reference/supported-platforms), [new iPhone start order](https://docs.flutter.dev/release/breaking-changes/uiscenedelegate)
- LiveKit: [Flutter SDK](https://github.com/livekit/client-sdk-flutter), [CallKit example](https://github.com/livekit-examples/flutter-callkit), [ports](https://docs.livekit.io/home/self-hosting/ports-firewall/)
- iPhone: [call push and CallKit](https://developer.apple.com/documentation/pushkit/responding-to-voip-notifications-from-pushkit), [vibration while recording](https://developer.apple.com/documentation/avfaudio/avaudiosession/setallowhapticsandsystemsoundsduringrecording(_:)), [account types](https://developer.apple.com/support/compare-memberships/), [App Store rules](https://developer.apple.com/app-store/review/guidelines/) (1.2, 2.5.14, 4.8, 5.1.1), [TestFlight](https://developer.apple.com/testflight/), [Xcode 27 from April 2027](https://developer.apple.com/news/?id=k1mtkt1k)
- Android: [full-screen rule](https://support.google.com/googleplay/android-developer/answer/13392821), [target version](https://developer.android.com/google/play/requirements/target-sdk), [call notification](https://developer.android.com/develop/ui/views/notifications/call-style), [service types](https://developer.android.com/develop/background-work/services/fgs/service-types), [developer verification](https://developer.android.com/developer-verification)
- Builds: [GitHub runner prices](https://docs.github.com/en/billing/reference/actions-runner-pricing), [included use](https://docs.github.com/en/billing/reference/product-usage-included), [protected branches](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-protected-branches/about-protected-branches)
- Phone storage: [SQLite with encryption](https://github.com/simolus3/sqlite3.dart/blob/main/sqlite3/doc/hook.md), [secure storage](https://pub.dev/packages/flutter_secure_storage)
- EDRAK: `EDRAK_DESIGN.md` v1.0.7, Milestone 5 (SRS), Milestone 6 v2, `PHONE_API.md`, contracts v1.2
- Own checks of the reference code on 24 December 2026: golden set 113 of 113, mutations 34 of 34, and the runs behind rule R7 and tasks 6.1 and 6.2
