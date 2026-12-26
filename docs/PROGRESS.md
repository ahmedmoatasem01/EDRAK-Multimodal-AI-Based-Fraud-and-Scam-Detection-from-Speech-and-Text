# Progress

One line per task of `docs/PLAN.md`. A task is finished when its "Done when" check was run and passed.

| Task | State | Result | Date |
|---|---|---|---|
| 0.1 | Finished, with less free disk than planned | `flutter doctor` shows no error for Android; uv 0.14.0 answers. Flutter 3.50.4, JDK 21.0.13.1, Developer Mode and long paths are set. The plan asks for 30 GB free; about 21 GB are free after a clean-up | 2026-12-25 |
| 0.2 | Finished | `tools/check_tree.py`: 27 folders, 0 problems. It fails when a folder is missing | 2026-12-24 |
| 0.3 | Finished | `tools/check_copies.py`: 56 files, 0 problems. It fails when one letter in a copy is changed | 2026-12-24 |
| 0.4 | Finished | All files exist, and every path named in `CLAUDE.md` exists, except `.env` | 2026-12-24 |
| 0.5 | Finished | A black screen with the logo opens on Android 16 (emulator). An encrypted database opens there: `PRAGMA cipher` is `chacha20`. All packages of Appendix D install together | 2026-12-24 |
| 0.6 | Finished | 61 tests pass: 113 of 113 golden checks and 34 of 34 mutations caught. `GET /v1/health` answers | 2026-12-24 |
| 0.7 | Finished | All six jobs of the phase 0 pull request are green: app checks, Android build, server, contracts, secret scan, iPhone simulator. The simulator shows the logo, and `PRAGMA cipher` is `chacha20` there too | 2026-12-25 |
| 0.8 | Finished | One command starts PostgreSQL, LiveKit and Mailpit, all healthy. A phone on the Wi-Fi opened the health page after `infra/open_dev_ports.ps1` opened the firewall ports. Not tried: LiveKit's Windows program, and the PostgreSQL that is already installed | 2026-12-25 |
| 0.9 | Finished, except Firebase | The app builds and runs without any secret. With `key.properties` both shared keys are used. The keys are CI secrets. There is no `google-services.json` yet. The fake back end itself comes in task 1.8 | 2026-12-24 |
| 0.10 | Finished | The rule is in `README.md`. `main` is not protected on GitHub yet: the owner said "not now" | 2026-12-24 |
| 1.1 | Finished | `flutter test`: 231 tests pass. All 213 colour names, 13 text styles, the space, radii, touch size and 25 movements equal `tokens.json`. The checks fail when a value changes or when a colour is written outside `lib/design`. Readex Pro and its licence are bundled | 2026-12-25 |
| 1.2 | Finished | 25 icons, the logo, the wallpaper and the app icon stand beside their approved pictures in the comparison sheet and look the same. Three icons are in no picture and wait for the approval at 1.6 with the gallery | 2026-12-25 |
| 1.3 | Finished. Its pictures were made on Linux with task 1.6 | 9 components with 35 states. Those with an approved picture look the same beside it. 246 tests pass on Windows: every state fits at 100 % and 200 % text, every tap area is at least 48 x 48, keyboard and screen reader work | 2026-12-25 |
| 1.4 | Finished. Its pictures were made on Linux with task 1.6 | 9 components with 30 states. Those with an approved picture look the same beside it. The tests also check: the hold button sends only after 1.5 seconds and never after a tap, a short hold or a finger that slides away; the ring opens twice; own and Arabic messages | 2026-12-25 |
| 1.5 | Built. One check is open: "no visible bands" on a real phone. Its pictures were made on Linux with task 1.6 | Footer and dock look the same beside their pictures. The light of the call differs from the pictures by 1 to 2 of 255 (middle value), and neighbouring points never differ by more than 1, so there are no hard steps on the computer | 2026-12-25 |
| 1.6 | Finished. Approved by Ahmed on 2026-12-25 | 106 pictures were made on Linux, looked at, and committed. The gallery is in the dev build: start the app and tap the logo. It shows all parts of 1.2 to 1.5 in 21 sections. A test scrolls through all of it. It also runs in the Android build on an emulator (Android 16), with the app icon on the launcher. Still to check on a real phone: bands in the glow, and smooth edges (the emulator draws them jagged) | 2026-12-25 |
| 1.7 | Finished | 85 example files: 33 live messages, 42 requests and errors, 10 for the listener. The Python test accepts all of them, finds an example for every message and every request, and refuses 20 wrong ones. The Dart test reads the phone's 75 files, and writing them again gives the same content (`health` is only opened: the app never asks for it). 351 app tests and 171 Python tests pass. A place after an emoji is right in both languages | 2026-12-25 |
| 1.8 | Finished | The app runs with no server. All 10 scripts play to their end in the tests, with the level the rules give. 31 tests also cover: a break of the connection, missed, declined and early ended calls, block, "I already did it", wrong codes, my own messages and calls. 383 app tests and 171 Python tests pass. On an emulator (Android 16) without a network, "Bank scam in a chat" played to its end | 2026-12-25 |
| 1.9 | Waits for the team | It needs two Android phones and a Firebase project. Phase 2 goes on meanwhile | 2026-12-25 |
| 2.1 | Done | Beside `01_welcome.png` it looks the same; the words stand one point lower. The movement of the design runs once. Both buttons are pressed in tests, on screens of 390, 360 and 320 wide, with 100 % and 200 % text, and with all 10 scripts | 2026-12-25 |
| 2.2 | Done | The frame beside `02c_calls.png` looks the same, apart from the call icon of the round button. Every button is pressed in tests, at 390 and 360 wide, with 100 % and 200 % text. The store reaches the end of all 10 scripts | 2026-12-25 |
| 2.3 | Done | Beside `02_chats.png` it looks the same; the filters stand one point higher. All 10 scripts play to their end on the page; every button and filter is pressed at 390 and 360 wide, with 100 % and 200 % text | 2026-12-25 |
| 2.4 | Done | Beside `03_chat_warning.png` everything except the warnings looks the same; those come with 2.5. The scripts play to their end in the open chat; every button is pressed at 390 and 360 wide, with 100 % and 200 % text; a message written without a connection goes out later. The sound of voice notes comes with 5.6 | 2026-12-25 |
| 2.5 | Done | Beside `03_chat_warning.png` the warned chat looks the same, apart from the two safer texts of the copy table (marked with a star there). A test reads the tables E.1 to E.4 of `docs/COPY.md` and compares every text. All buttons are pressed at 390 and 360 wide, with 100 % and 200 % text, also with an open keyboard | 2026-12-25 |
| 2.6 | Done | Beside `03b_chat_hold_to_send.png` and `03c_chat_blocked.png` it looks the same. A code goes out only after 1.5 seconds; a tap or an early release sends nothing. Block, Undo and Unblock are pressed at 390 and 360 wide, with 100 % and 200 % text | 2026-12-25 |
| 2.7 | Done | Beside `02c_calls.png` it looks the same, apart from the approved call button at the bottom. Search, the three filters and the tap that calls are tested, at 390 and 360 wide, with 100 % and 200 % text. The tap opens the call screen with 2.8 | 2026-12-25 |
| 2.8 | Done | Beside `04_call.png` it looks the same, without the keypad. Calling, talking, speaker, mute, the arrow, the bar back and the end are pressed at 390 and 360 wide, with 100 % and 200 % text; the call scripts open and leave the page by themselves. Speaker and mute only change their look until the real sound comes in phase 3. The notice and the ringing pages are 2.17; until then the test person answers | 2026-12-25 |
| 2.9 | Done | Beside `05_call_warning.png` it looks the same, without the keypad. The card, its cross, both buttons, the bar after hiding and "Show" are pressed at 390 and 360 wide, with 100 % and 200 % text. The page keeps its embers and the bar until the call ends. Sound and vibration come with 3.8 and 6.12 | 2026-12-25 |
| 2.10 | Done | Beside `06_help_now.png` and `06b_help_now_step_done.png` it looks the same, except the longer text of the first row (star in `docs/COPY.md`). Every button is pressed at 390 and 360 wide, with 100 % and 200 % text. The rows of all objects are compared with table E.4. The dialler was tested with a stand-in, not yet on a phone. The number of the bank is typed in on My profile (2.16); until then "Call" says "Use the number on your card" | 2026-12-25 |
| 2.11 | Done | Beside `07_shield.png` it looks the same. The three states of R10, the rows, the dot and every button are pressed or compared at 390 and 360 wide, with 100 % and 200 % text; every script plays to its end on this page. **Stop for approval** | 2026-12-25 |
| 2.11 | Done | Run on the Android emulator (Android 16): the call scam from the first ring to "Call ended", then Shield, its row, "I shared it", Help now and a tick | 2026-12-25 |
| 2.11 | Approved | The pages and the open points of 2.1 to 2.11 are approved | 2026-12-25 |
| 2.12 | Done | Email, code, invite, consent, "Not now" and name. Every button is pressed at 390 and 360 wide, with 100 % and 200 % text; a new account joins on all ten scripts; wrong, old and too many codes; Google with and without an invite. No approved picture exists | 2026-12-25 |
| 2.13 | Done | Notifications, microphone, full-screen calls, "Test ring", the help for six makers. Every button is pressed at 390 and 360 wide, with 100 % and 200 % text. On the Android 16 emulator: the phone's two questions, a "no" to the microphone, and a ring of 10 seconds. Not checked: a real phone, an iPhone, the menus of the six makers | 2026-12-25 |
| 2.14 | Done | "New chat", "New call" and "Add by email". Every button is pressed at 390 and 360 wide, with 100 % and 200 % text, on all ten scripts, also an unknown email and no connection. No approved picture exists | 2026-12-25 |
| 2.15 | Done | The page of a person: save, rename and remove the name, message, call, block, unblock, report, the seal and the official sites, a deleted account. Every button is pressed at 390 and 360 wide, with 100 % and 200 % text; it opens on every script with a conversation. "Report" still leads to the page of task 2.20. No approved picture exists | 2026-12-25 |

## Waiting for the team

| What | Needed for |
|---|---|
| Free disk space: 30 GB is the plan's number | Android builds, from 1.1 on |
| A second copy of the shared Android keys in a safe place, and passing them to the members | 0.9 |
| Yes or no: a message of one or two words in Arabic letters is "Not checked" (`docs/DECISIONS.md`) | 6.1 |
| A free Firebase project | 1.9 |
| Two Android phones | 1.5 and 1.9 |
| A second person looks at phase 0, which was merged without a review | As soon as possible |
