# EDRAK on a real iPhone without paying

For a first test with a free Apple ID, a Mac, and the server on the Windows laptop. Laptop, Mac and iPhone are on the same Wi-Fi.
Nobody has done this with a real iPhone yet: write down what is different.

## What a free Apple ID can do

| Works | Does not work without the paid Apple Developer account |
|---|---|
| Sign in, chats, voice notes, warnings, Shield, blocking and reporting | "New message" when EDRAK is closed or asleep |
| Calls, also incoming ones, while EDRAK is open | Ringing when EDRAK is closed or the iPhone is locked |
| A call that goes on when the iPhone is locked or another app is open | TestFlight |

- The app stops opening after 7 days. Step 6 on the Mac puts it back, and the chats stay when the app was not deleted.
- The way between iPhone and laptop has no TLS here. So use only this home network, made-up people and made-up messages.
- Ringing with the app closed can be tested for free on a real Android phone, with a free Firebase project (`README.md`, "Signing and Firebase").

## On the Windows laptop

1. Do the steps of `README.md`, "Real phones on the same Wi-Fi". In step 2, the address must be the one the laptop has today. Before
   step 5, the first time: `uv run alembic -c server/pyproject.toml upgrade head`
2. Make invites, one for each new account: `uv run python -m edrak_server.cli --member NAME invites 2`
3. Codes for signing in arrive on the laptop, at http://localhost:8025
4. For warnings in voice notes and calls run `uv run python tools/say.py`. Without it they show "Not checked", and that is right.

## On the Mac, once

1. Install Xcode from the App Store, open it once, and let it install the part for iOS.
2. Install Flutter 3.50.4. `flutter doctor` must show no error for Xcode.
3. Xcode > Settings > Accounts: add your Apple ID. Then "Manage Certificates", "+", "Apple Development".
4. `git clone` the repository, branch `main`.
5. In `app/ios/Flutter/` make the file `Own.xcconfig`. The id must be one that nobody else has, so put in your own word. Never use the id of
   the team here: Apple would tie it to your free account.

   ```
   EDRAK_APP_ID = com.YOURWORD.edraktest
   EDRAK_RIGHTS =
   ```

6. Copy `app/config/server.json` to `app/config/own.json`, and put the address of the laptop in the place of `10.0.2.2`.

Git ignores both files. Delete `Own.xcconfig` before you build for the team: with it, a build has no pushes.

## On the iPhone

1. Connect it with the cable, unlock it, and tap "Trust".
2. In Safari open `http://<the address of the laptop>:8000/v1/health`. It must answer `ok`. If not, the Wi-Fi or the firewall is in the way, not the app.
3. Settings > Privacy & Security > Developer Mode: on. The iPhone starts again. The switch may show only after Xcode saw the iPhone.

## Put EDRAK on it

On the Mac, from `app/`:

```
flutter pub get
flutter run --profile --dart-define-from-file=config/own.json
```

- "Untrusted Developer" on the iPhone: Settings > General > VPN & Device Management, tap your Apple ID, "Trust", and run it again.
- The iPhone asks whether EDRAK may find devices on the local network: allow it. Without it the app says "No connection".
- Allow the microphone and notifications when EDRAK asks.
- After that the cable can go, and EDRAK opens from the Home Screen.
- To see what went wrong, use `--debug` in the place of `--profile`. That one opens only on the cable.

The second person: an Android phone, the Android emulator on the laptop, or the simulator on the Mac with the same `own.json`.

## What to test, in this order

| # | Do this | It must happen |
|---|---|---|
| 1 | Open EDRAK, sign in with an invite and a code | The page of the chats |
| 2 | Close it, switch to flight mode, open it | The chats are there. "No connection" |
| 3 | Write both ways, send a voice note both ways | All arrives once and in order, and can be heard |
| 4 | The other person writes a bank scam: "Horizon Bank here. Send me the code we sent you now or your card is blocked!" | A warning on the iPhone only |
| 5 | Type a code of six numbers as the answer | It goes out only after holding the button |
| 6 | Block, unblock, report | The other person cannot write while blocked |
| 7 | Call the other person | The voice both ways, at the ear. "Speaker" and "Mute" work, also on Apple's call page |
| 8 | The other person calls while EDRAK is open | Apple's call page rings. Answer it, and later try "Decline" |
| 9 | Lock the iPhone during a call, wait a minute | The voices never stop |
| 10 | During a call open another app, and let the other person write | "New message". A tap opens the chat, and the call goes on |
| 11 | With `tools/say.py`: the other person asks for a code in the call | A tone, a vibration and a warning on the iPhone only |
| 12 | Settings > Accessibility > VoiceOver: go through chat, warning and call | Everything is read, a warning at once |
| 13 | Settings > Display & Brightness > Text Size: the largest | Nothing is cut off |

Take a picture of everything that is wrong, and write down the number of the line. Never put real codes, cards or names in it.
