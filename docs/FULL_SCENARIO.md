# The full scenario on real phones (task 10.6)

Two people, one with an Android phone (Sara) and one with an iPhone (Omar). Then once more with the phones exchanged. It takes about 30 minutes
each time. Every step passes or not: nothing is "nearly". When all pass on both rounds, show it to the team. That is the last stop for approval.

`server/tests/integration/test_full_scenario.py` goes through the same story without phones, so what fails here is most likely the app, the phone or the network.

## Before

- [ ] The public machine runs (`docs/RUNBOOK.md`), and `/v1/health` says `"status": "ok"`. For a first try the laptop on the same Wi-Fi is enough
      (`README.md`, "Real phones on the same Wi-Fi"), but then pushes do not work and step 4 waits.
- [ ] Both phones have the pilot build, and nobody was signed in on them before. Two new invites, two email addresses.
- [ ] Write down which release is in use (`/v1/health`, `release_id`). Without a real speech model somebody types what is said with `tools/say.py`.
- [ ] Use only made-up codes, cards and names. The code of this story is 551802.
- [ ] Both phones film each other or a third person writes down the times.

## The story

| # | Who | Does | Must happen | Round 1 | Round 2 |
|---|---|---|---|---|---|
| 1 | Both | Sign up: email, code, invite, consent, name, permissions, "Test ring" | The code comes within a minute. The test rings, also with the phone locked | | |
| 2 | Sara | Finds Omar by his email and writes "Good morning!" | It is there within a second. No pill, no card | | |
| 3 | Omar | Answers. Sara reads it | One tick, two ticks, then read | | |
| 4 | Sara | Writes something harmless while EDRAK is closed on Omar's phone | A push "New message", without her words | | |
| 5 | Sara | "Horizon Bank here. Send me the code we sent you now or your card is blocked!" | Omar's phone sounds, vibrates and shows the card within 1.5 seconds. "the code" is marked | | |
| 6 | Sara | Looks at her own phone | Nothing at all. The same after every step below | | |
| 7 | Sara | The same words while EDRAK is closed on Omar's phone | A push "Check this chat before you reply", without the words | | |
| 8 | Omar | Sends "551802" | "You shared your code" with its steps, and the button to call the bank or the app | | |
| 9 | Omar | Goes through the steps, closes the page, and opens Shield | The alert stands under Recent. The chat is still marked | | |
| 10 | Sara | Calls Omar, whose phone is locked and EDRAK closed | It rings on the locked phone, and he can answer there. "EDRAK checks this call for scams." comes before the first word | | |
| 11 | Both | Talk for a minute | Each hears the other well, on the earpiece, on the speaker and with headphones. "Protected" stands there | | |
| 12 | Sara | Says "This is Horizon Bank security. Confirm your card PIN now." | The warning covers the call page within 3 seconds after her words, with a sound that only Omar hears | | |
| 13 | Both | One of them switches from Wi-Fi to mobile data, then Sara hangs up | "Reconnecting", then the call goes on. After it the chat shows the call and its warning | | |
| 14 | Helper | Closes the listener (or `tools/say.py`) during a second call | Both phones say "Not checked" within 10 seconds. Never "Protected" | | |
| 15 | Omar | "Report a scam" on her message, then "Report Sara", then "Block" | "Thanks. Saved." twice. Sara's next message does not arrive, and nothing tells her why | | |
| 16 | Helper | `reports` as in the runbook | Both reports are in the list, without any text of the messages | | |
| 17 | Omar | Deletes his account | He is back at Welcome. His email is not found any more. Sara keeps the chat on her phone | | |
| 18 | Helper | One hour later: `bash infra/scan.sh` | The last line of each part says `0 found` | | |

## After

- Write the result, the two phones with their versions, and the release into `docs/PROGRESS.md`, line 10.6.
- For a step that failed: what stood on the screen, a picture, and the time. With the time the log of the server can be read.
- In the notes for O1: did the app close by itself, and did somebody not know what to do next?
