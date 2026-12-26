# EDRAK

A chat and calling app for Android and iPhone that warns people when a conversation turns into a risky request.
Graduation project. The app is in development: see `docs/PROGRESS.md`.

| Folder | What it is |
|---|---|
| `app/` | The phone app (Flutter) |
| `server/` | The server (Python, FastAPI) |
| `listener/` | Hears calls and voice notes and sends text to the server (Python) |
| `ai/` | The AI slots: interfaces and stand-ins. Real models come later |
| `contracts/` | The data formats and the golden conversations |
| `design/` | The approved look |
| `docs/` | The plan, progress, decisions and texts. Start with `docs/PLAN.md` |

There is no licence file yet: who owns the results is still an open question.

## Set up a Windows computer

Clone into a short path without spaces, such as `C:\dev\edrak`: Android builds can fail on a path with spaces. Keep 30 GB free.

1. Turn on **Developer Mode**: Settings > System > For developers.
2. `git config --global core.longpaths true`
3. [Flutter 3.50.4](https://docs.flutter.dev/release/archive), unpacked to `C:\dev\flutter`, with `C:\dev\flutter\bin` on the path.
4. [JDK 21](https://adoptium.net/temurin/releases/?version=21), then `flutter config --jdk-dir <its folder>`.
5. The Android SDK, then `flutter config --android-sdk <its folder>`.
6. uv: `winget install --id astral-sh.uv -e --version 0.14.0`
7. Docker Desktop, for the development services.

`flutter doctor` must show no error for Android. An error about Visual Studio does not matter: we build no Windows app.

## Run

The app, from `app/`. It needs no server and no secret:

```
flutter pub get
flutter run --dart-define-from-file=config/dev.json
```

It talks to a fake back end inside the app. Tap the logo for the menu of the team: the gallery, and ten scripts to play. For trying the
screens: `mona@mail.example` and `hr@mail.example` can be found, any code signs in except `000000` (wrong) and `111111` (too old), and an
email that starts with `new` needs an invite.

The services (PostgreSQL on port 5433, LiveKit on 7880, and Mailpit, a mailbox at http://localhost:8025), from the main folder:

```
docker compose -f infra/docker-compose.dev.yml up -d --wait
```

The server, from the main folder. Then open http://localhost:8000/v1/health:

```
uv run alembic -c server/pyproject.toml upgrade head
uv run uvicorn edrak_server.main:app --reload
```

### The app with the real server

`config/server.json` instead of `config/dev.json`, from `app/`, while the server runs. Signing in, the profile, contacts,
messages, voice notes, warnings and calls work. Until the real models are there, Shield says "Basic checks" (rule R10). The sound of
voice notes waits in `data/notes`, encrypted.

```
flutter run --dart-define-from-file=config/server.json
```

A new account needs an invite: `uv run python -m edrak_server.cli --member NAME invites 1`, from the main folder. The code of the
sign-in lands in Mailpit, http://localhost:8025. The address in the file is the laptop as an Android emulator sees it. For a real phone
write the laptop's Wi-Fi address there and start the server with `--host 0.0.0.0`; do not commit that change.

The test with two phones (tasks 4.9 and 5.5) uses one emulator, two new invites, and takes about a minute after the build:

```
flutter test integration_test/two_phones_test.dart --dart-define-from-file=config/server.json --dart-define=EDRAK_TEST_INVITES=FIRST,SECOND -d <device>
```

The test of the warnings (task 6.12) works the same way: a bank scam typed on the second phone must warn only the first one, within 1.5
seconds. With `--dart-define=EDRAK_TEST_PICTURE_SECONDS=5` each page stands still for pictures:

```
flutter test integration_test/warning_test.dart --dart-define-from-file=config/server.json --dart-define=EDRAK_TEST_INVITES=FIRST,SECOND -d <device>
```

The test with breaks (task 5.1) needs one new invite, an emulator, and port 8000 free, because it starts and stops the server
itself. From `app/`, then from the main folder. It takes about two minutes after the build:

```
flutter build apk --debug --target-platform android-x64 -t integration_test/break_test.dart --dart-define-from-file=config/server.json --dart-define=EDRAK_TEST_INVITES=INVITE
uv run python tools/break_test.py emulator-5554
```

The test of a closed account (tasks 8.2 and 8.5) reports a person, and the program plays the team: it suspends the account, opens it
again, and looks for it after it was deleted. It needs two new invites, and port 8000 free. It takes about one minute after the build:

```
flutter build apk --debug --target-platform android-x64 -t integration_test/closing_test.dart --dart-define-from-file=config/server.json --dart-define=EDRAK_TEST_INVITES=FIRST,SECOND
uv run python tools/closing_test.py emulator-5554
```

The test of the storage (task 5.2) kills the app, copies its files and installs it again. It needs no server, only an emulator:

```
flutter build apk --debug --target-platform android-x64 -t integration_test/storage_test.dart --dart-define-from-file=config/server.json
uv run python tools/storage_test.py emulator-5554
```

The test of the delivery (task 5.4) kills the app again and again while messages come in. It needs the running server, an emulator, and
two new invites: one goes into the app, the other to the program. It takes about two minutes after the build:

```
flutter build apk --debug --target-platform android-x64 -t integration_test/delivery_test.dart --dart-define-from-file=config/server.json --dart-define=EDRAK_TEST_INVITES=FIRST
uv run python tools/delivery_test.py emulator-5554 SECOND
```

The test of voice notes (task 5.6) uses the real microphone and speaker of the emulator, the running server, and two new invites. The
numbers are the seconds of each note; 300 takes about eight minutes. The microphone must be allowed before the app starts:

```
flutter build apk --debug --target-platform android-x64 -t integration_test/note_test.dart --dart-define-from-file=config/server.json --dart-define=EDRAK_TEST_INVITES=FIRST,SECOND --dart-define=EDRAK_TEST_SECONDS=5,300
adb install build/app/outputs/flutter-apk/app-debug.apk
adb shell pm grant com.edrakteam.edrak android.permission.RECORD_AUDIO
adb shell am start -n com.edrakteam.edrak/.MainActivity
adb logcat -s flutter
```

The test of a call (task 7.3) has real sound both ways: the program is the other person, takes the call, and calls back. LiveKit must give
an address that the emulator and the laptop both reach, so start it with `LIVEKIT_NODE_IP` as for real phones (below). The last number is
the length of the first call in seconds:

```
flutter build apk --debug --target-platform android-x64 -t integration_test/call_test.dart --dart-define-from-file=config/server.json
uv run python tools/call_test.py emulator-5554 FIRST SECOND 20
```

The test of the ringing (task 7.4) runs the server itself, so stop yours first. It plays Google: what the server sends to Firebase goes to
the emulator as the broadcast that Google's service sends on a phone. It closes the app, locks the emulator with a PIN (and takes the PIN away
again), and lets it ring. One name or more at the end runs only those cases:

```
flutter build apk --debug --target-platform android-x64 -t integration_test/ring_test.dart --dart-define-from-file=config/server.json
uv run python tools/ring_test.py emulator-5554 FIRST SECOND closed_and_locked nobody_answers
```

`twenty_calls` (task 7.10) takes about 15 minutes: ten calls on the Wi-Fi and ten on the mobile network of the emulator, with the app open,
closed, and closed on a locked phone.

The cases that begin with `warned_` belong to task 7.9: `tools/say.py` runs as the listener, and the other person asks for a code. In the
cases that begin with `message_` the other person writes during the call, while EDRAK is not on the screen.

`at_the_ear`, `normal_call` and `other_network` belong to task 7.7. No emulator has an earpiece or a headset, so this list stays for two real
phones, on each of them, during one call:

1. The sound comes out at the ear. "Speaker" changes to the loudspeaker and back.
2. The screen goes dark at the ear and bright away from it, and stays bright with the loudspeaker.
3. A Bluetooth headset that is switched on during the call takes the sound, and gives it back when it is switched off. "Speaker" wins over it.
4. "Mute": the other person hears nothing. On an iPhone the same with the button on Apple's call page.
5. A normal phone call comes in. Declined, the call goes on. Answered, the call of EDRAK ends on both phones.
6. Switch the Wi-Fi off, and on again. The page may show "Reconnecting", and the voices come back.
7. Lock the phone, wait a minute, unlock it. The voices never stop.
8. A warning (`tools/say.py`): the tone is heard at the ear and in a headset, the phone vibrates, and the other person hears no tone, also with
   the loudspeaker. The same with another app open, and with the phone locked.

### Voice notes and calls with typed words

There is no speech model yet, so voice notes and calls show "Not checked". This program is the listener, with you in the place of the speech
model. It asks for the words of each voice note. In a call it gives each person a number, and `1 send me the code` is what number 1 says. Start
it from the main folder, next to the server:

```powershell
uv run python tools/say.py
```

The listener by itself is `uv run python -m edrak_listener.main`, with `EDRAK_LISTENER_KEY` and `EDRAK_LISTENER_URL`. With
`EDRAK_RELEASES_DIR` it hears with the speech model of the release that the server uses. Without a real speech model it says so and gets nothing to hear.

This tries the server, LiveKit and the listener together, with two people without an app. It needs port 8000 and two invites:

```powershell
uv run python tools/listener_test.py FIRST SECOND
```

### With the PostgreSQL 18 that is already installed

Instead of the one in Docker. `psql` asks for the password of your own `postgres` user:

```
psql -U postgres -c "CREATE ROLE edrak LOGIN PASSWORD 'edrak_dev'" -c "CREATE DATABASE edrak OWNER edrak"
docker compose -f infra/docker-compose.dev.yml up -d --wait livekit mailpit
```

It answers on port 5432, so write `127.0.0.1:5432` in the database address.

### Real phones on the same Wi-Fi

1. Find the laptop's Wi-Fi address with `ipconfig`.
2. Copy `.env.example` to `.env` and set `LIVEKIT_NODE_IP` to that address.
3. Open the ports once, in a PowerShell window started as administrator: `infra\open_dev_ports.ps1`. Only devices on the same
   network can use them. `infra\open_dev_ports.ps1 -Close` closes them again.
4. Start the services: `docker compose --env-file .env -f infra/docker-compose.dev.yml up -d --wait`
5. Start the server for the network: `uv run uvicorn edrak_server.main:app --host 0.0.0.0`
6. On the phone, open `http://<the address>:8000/v1/health`.

An iPhone with a free Apple ID, step by step: `docs/IPHONE_TEST.md`.

If a call connects but has no sound, Docker is blocking the audio. Stop that part
(`docker compose -f infra/docker-compose.dev.yml stop livekit`), download LiveKit 1.14.1 for Windows from
[its releases](https://github.com/livekit/livekit/releases/tag/v1.14.1), and run
`livekit-server.exe --config infra/livekit/dev.yaml --node-ip <the address>`.

## Test

| What | Command | From |
|---|---|---|
| App | `flutter analyze` and `flutter test` | `app/` |
| App on a phone or emulator | `flutter test integration_test/start_test.dart -d <device>` | `app/` |
| Speed of the app, on a phone that hangs on the cable | See below | `app/` |
| Server, listener, AI | `uv run pytest` | main folder |
| Style | `uv run ruff check .` and `uv run ruff format --check .` | main folder |
| Example messages, after a change of the protocol | `uv run python tools/make_fixtures.py` | main folder |
| Dart models, after a change in `lib/data/models` | `dart run build_runner build` | `app/` |
| A new migration, after a change in `server/src/edrak_server/db/models.py` | `uv run alembic -c server/pyproject.toml revision --autogenerate --rev-id 0002 -m "what changes"`, with the next number. Read the file before you commit it. Alembic does not find check rules: write them by hand, a test compares them | main folder |
| The public machine, on this laptop | `bash infra/check_pilot.sh` | main folder |
| 30 people and 5 calls with sound at the same time | `uv run python tools/load_test.py 30` (port 8000 must be free) | main folder |
| Known security holes in the packages, before a release | `uv run python tools/check_packages.py` | main folder |
| A release of the AI team: how to make, check and use one is in `docs/AI_PLUGIN_GUIDE.md` | `uv run python tools/check_release.py <id>` | main folder |
| Copied files and folders | `python tools/check_copies.py` and `python tools/check_tree.py` | main folder |

Speed (task 3.5), about one minute after the build. The phone is unlocked, not in battery saving, and nothing else runs on it:
`flutter drive --profile --driver=integration_test/speed_driver.dart --target=integration_test/speed_test.dart --dart-define-from-file=config/dev.json --dart-define=SPEED_COUNTS=true -d <device>`
It fails when 1 % of the frames or more are late. The numbers are in `app/build/integration_response_data.json`. On an emulator leave out
`SPEED_COUNTS`: it only shows that the test runs.

Picture tests: every state of the gallery has a picture. Linux makes and compares them, so on Windows they are skipped.
After a change of the look:
1. Push the branch a second time under the name `pictures/<anything>`. The workflow `goldens` makes the pictures and offers them as the download `pictures`.
2. Look at them, put them into `app/test/goldens/pictures/`, and commit them.

To see every page beside the approved picture: `EDRAK_SCREENS=1 flutter test test/goldens/screens_test.dart`, then open `app/build/screens/`.
To see every part beside the approved picture, on any computer: `EDRAK_SHEET=1 flutter test test/goldens/sheet_test.dart`, then open `app/build/gallery/`.

The tests with a database are skipped unless `EDRAK_TEST_DATABASE_URL` is set, and those with real sound unless
`EDRAK_TEST_LIVEKIT_URL` is set (see `.env.example`). CI always runs them.

## The pilot build

It talks to the public machine (`docs/RUNBOOK.md`) and has nothing of the fake back end or the dev pages in it. `EDRAK_SERVER_URL` in
`app/config/pilot.json` must hold its address. From `app/`, without `--no-pub`, which would leave the test packages in:

```
flutter build apk --release --dart-define-from-file=config/pilot.json
python ../tools/check_pilot_build.py build/app/outputs/flutter-apk/app-release.apk
```

The second line looks into the finished app and must say "0 problems". The build is signed with the release key, so a phone with a dev build must
delete that first, and its chats go with it.

For an iPhone, on a Mac with Xcode. The workflow `ios` does the same without a signature, by hand, once a week, and when it changes:

```
flutter build ios --release --no-codesign --dart-define-from-file=config/pilot.json
python3 ../tools/check_pilot_build.py build/ios/iphoneos/Runner.app
```

### What the owner of the Apple Developer account does first (task 3.7)

1. Register the app id `com.edrakteam.edrak` with the rights Push Notifications and Time Sensitive Notifications.
2. Make the app record in App Store Connect with that id.
3. Make a push key (`.p8`) for the server, see below.
4. Decide who may put the signing files into the CI secrets. After that the upload to TestFlight is written and tried.
5. Answer Apple's question about encryption. The facts: TLS to the server, encrypted sound in calls (WebRTC), and an encrypted database on
   the phone (ChaCha20). All three are published standards; the last two do not come from iOS. The answer is a legal statement, so the team
   gives it and not this repository.
6. Look through `app/ios/Runner/PrivacyInfo.xcprivacy` with the privacy owner. It is a draft of what Apple shows about the app.

## Signing and Firebase

Without these files everything builds and runs; only push and Google sign-in are off.

| File | Put it in | What it is |
|---|---|---|
| `key.properties` | `app/android/` | Passwords and places of the shared debug key and the release key |
| `google-services.json` | `app/android/app/` | The team's Firebase project |

The server needs two more to send pushes. They lie outside the repository, and `.env` says where (`.env.example`):

| File | What it is |
|---|---|
| The service account of the same Firebase project (JSON) | Pushes to Android phones |
| The push key of the Apple account (`.p8`), with its id and the id of the team | Pushes to iPhones. A build that Xcode puts on a phone also needs `EDRAK_APNS_URL=https://api.sandbox.push.apple.com` |

The team passes them on privately, never through git or a chat group. Git ignores them. After copying `key.properties`, correct the two
`storeFile` lines to where the keys are on your computer. CI holds the keys as the secrets
`ANDROID_DEBUG_KEYSTORE_BASE64`, `ANDROID_RELEASE_KEYSTORE_BASE64` and `ANDROID_KEY_PROPERTIES`; no workflow uses them yet. Losing the release key means the app can
never be updated in the store under the same name, so keep a second copy in a safe place.

## How we work

- Phase 0 is one branch and one pull request. From phase 1 on: **one branch and one pull request per task** of `docs/PLAN.md`.
- A second person reviews every pull request.
- **Nothing is merged before CI is green.**
- A task is finished when its "Done when" check passes. The result goes into `docs/PROGRESS.md`.
- Secrets live only in `.env` and in CI secrets.
