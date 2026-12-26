# Security review

Task 8.8, 2026-12-26, on the code of branch `task-8.8`. **No open finding of high severity.**

It was done by Claude Code, which also wrote most of this code. So it is no independent test: before EDRAK goes beyond the pilot,
somebody else should look, with a real phone and a real machine.

## What was looked at

| Part | How |
|---|---|
| Sign-in, tokens, limits, every request and the live connection of the server | Read completely |
| Who may see what: contacts, blocks, chats, notes, calls, reports | Read, together with the tests that try it as a third person |
| Engine: masking and links | Read. 2,280 hostile texts of 4,000 characters, timed: the slowest took 0.7 s with 8 at the same time, none failed |
| Listener, LiveKit, tokens for rooms | Read, and tried with a real LiveKit |
| App: storage, links, what other apps can start, lock screen, logs | Read, the built APK looked through, tried on the emulator |
| Public machine: containers, TLS, ports, logs, backups, keys | Read, and `infra/check_pilot.sh` |
| Packages | `tools/check_packages.py`: 293 packages of Python and Dart, 0 known holes |
| CI | Read: every action has a fixed version, may only read, and gets no secret |

**Not looked at:** a real iPhone (its code was read, not tried), a real public machine, the packages of Gradle and Swift, the images of
PostgreSQL, LiveKit and Caddy, and the real AI models, which do not exist yet.

## Mended in this task

| # | Severity | What was wrong | Now |
|---|---|---|---|
| 1 | High | The server took in a whole voice note, 6 MB, before it looked who sends it. A stranger could send 400 at once and fill the memory of the machine | A note of somebody who is not signed in is not kept. One person can send 3 at the same time, all together 40 (`guard.py`) |
| 2 | High | In a call the listener heard only the newest microphone of a person. A changed app could bring a second, silent one: the other person still heard the voice, nobody checked it, and the phone said that the call is checked | Every microphone is heard. With more than 3 of one person the call shows "Not checked" (`room.py`). The new test failed before the change |
| 3 | Medium | The limits counted each IPv6 address on its own, and every home has millions of them | A block of addresses (/64) counts as one |
| 4 | Low | A push address could hold any character, and it becomes part of an address at Apple. The request, with our proof in it, could go to another place at Apple | Only letters, digits and `: _ -` |
| 5 | Low | The listener opened a voice note with every format that FFmpeg knows. Many are old and full of mistakes | Only AAC, which the app records |
| 6 | Low | Another app on the phone could choose the page on which EDRAK opens | EDRAK always begins at its own start |
| 7 | Low | The container of the server could change its own program | Read-only, without any special right |
| 8 | Medium | Found later, in task 9.5: ONNX Runtime, which came with task 9.2, sends events about its use to its maker unless it is told not to. Its paper `Privacy.md` says so | Switched off in `edrak_ai` before it is loaded, and in the image. A test and `infra/check_pilot.sh` look at it |

## Open

| # | Severity | What | What to do |
|---|---|---|---|
| A | Medium | Google sign-in trusts an address that Google checked once. For an address outside Gmail and Google Workspace, somebody who owned it earlier could still get in. **Google sign-in is off until the team gives the ids** | The team decides before it goes on. Proposal: such an address joins an account only with an email code. It needs a new text |
| B | Medium | Anybody can ask for codes for a known address, 15 a day, and use up the tries. Its owner then cannot sign in with a code until the next day. Whoever is signed in stays signed in | Accepted for the pilot: fewer codes protect against guessing. The team sees it when somebody complains |
| C | Medium | Whoever controls the machine can read what is waiting for phones | Cannot be solved on one machine. RUNBOOK, "Who can see what" |
| D | Low | Somebody with an account can keep the engine busy with long, strange messages, up to 600 a minute, so that decisions for others come later. Until then the phones say that it is not checked | Suspend the account. Limit it by length when it happens |
| E | Low | The list of open apps and screenshots show the chat | The team decides: hiding it also stops people from taking a screenshot as proof of a scam |
| F | Low | A sound that is turned around on one of two channels could be silent for the listener and not in a headset | Look at it with the real speech model |
| G | Low | A voice note lies in the app's own folder without encryption while it is recorded or played | No other app can read it. It is deleted right after, and at the next start |
| H | Low | Without the file with the team's signing key, a release build is signed with the key of the laptop | README, "Signing". Look at the signature before the build goes to a store (task 10.6) |
| I | Low | The server is the owner of the whole database, not only of its tables | A second user with fewer rights, when the machine is set up |

## Again

Before every release: `uv run python tools/check_packages.py`, and `bash infra/check_pilot.sh`, which CI also runs for each change. After
a change at sign-in, limits, calls or masking: look at that part again and add a line here.
