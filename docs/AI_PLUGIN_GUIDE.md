# How to put an AI model into EDRAK

For the person who has a finished model. Nothing in the server, the listener or the app has to be changed. Every command is typed in
PowerShell in the main folder. First set up the computer as `README.md` says, "Set up a Windows
computer".

- A model comes in as a part of a **release**: one folder with the models, the cut-offs, and the names of the rules.
- A release never changes. Its name, such as `r-1a2b3c4d5e`, is made from its content. Another file or another cut-off is another release.
- One release is in use. Changing it and going back is one command each, while the server runs.
- Model files never go into git. The folder `releases/` is ignored.

## Try it first with a model of random numbers

It has learned nothing, but it has the form of a real one. Do this once before the real model: it takes a few minutes and shows every step.

**1. Make the draft.** A draft is a folder with one folder for each model, and `release.json`.

```powershell
uv run python tools/random_model.py releases/draft/text
```

Save this as `releases/draft/release.json`:

```json
{
  "text": {"use": "onnx", "folder": "text"},
  "speech": {"use": "typed-words"},
  "links": {"use": "none"},
  "memory": {"use": "none"},
  "cutoffs": {"name": "random@1", "asks": 0.5, "mentions": 0.5, "updates": 0.5, "tactics": 0.5, "marketing": 0.5}
}
```

**2. Make the release.**

```powershell
uv run python tools/make_release.py releases/draft
```

It loads every part, and runs the shared test of each slot. Each line must end with `ok`. The last line is the name of the release. The folder
`releases/r-…` is there now, and the draft can go. When something is wrong, it says what, and makes nothing.

**3. Check it.** Write the name of your release instead of `r-…`.

```powershell
uv run python tools/check_release.py r-…
```

The random model guesses, so here the last line is `Does not pass.`. A real model must pass (see "Pass lines").

**4. Use it.** Start the services and the server, and tell the server where the releases are:

```powershell
docker compose -f infra/docker-compose.dev.yml up -d --wait
```

```powershell
uv run alembic -c server/pyproject.toml upgrade head
```

```powershell
$env:EDRAK_RELEASES_DIR = "releases"; uv run uvicorn edrak_server.main:app
```

In a second window, with your own name instead of `NAME`:

```powershell
$env:EDRAK_RELEASES_DIR = "releases"; uv run python -m edrak_server.cli --member NAME release r-…
```

**5. Look.** After a few seconds `http://localhost:8000/v1/health` shows the name of your release:

```powershell
curl.exe -s http://localhost:8000/v1/health
```

**6. Go back.**

```powershell
$env:EDRAK_RELEASES_DIR = "releases"; uv run python -m edrak_server.cli --member NAME release back
```

`/v1/health` shows the name from before. That was all.

## The text model (EDRAK-S1)

Its folder holds three files. `tools/random_model.py` writes all three, and is the best example.

| File | What it is |
|---|---|
| `model.onnx` | Inputs `input_ids` and `attention_mask`: int64, one row. Outputs `asks`, `mentions`, `updates`, `tactics`, `marketing`: float32, one row, one number for each column of `model.json` |
| `tokenizer.json` | The tokenizer, as the package `tokenizers` saves it |
| `model.json` | `name`, `version`, `kind`, `tokenizer` (its name), `max_tokens`, `tags`, and `outputs`: what each column means |

These mistakes are easy to make:

- **The numbers are probabilities.** Sigmoid and softmax belong into the ONNX file. A number below 0 or above 1 stops the model.
- **The training must use the same input.** `TextInput` in `ai/edrak_ai/models/text_input.py` makes the tokens from a card: the open requests, the
  message before, and this one. Use that class in the training, do not write it again. Otherwise the model reads something in the app that it
  never learned.
- **The seven tags** of `model.json` (`[CLS]`, `[SEP]`, `[open]`, `[prev]`, `[now]`, `[me]`, `[other]`, or your own names) must be *special* tokens of the
  tokenizer. Then nobody can write one of them in a message.
- **`max_tokens` is 100 to 128.** A longer message is read in pieces that overlap, and the highest number of all pieces counts.
- **The text is masked.** The model sees `<OTP_1>`, never the code. Speech comes in small letters and without punctuation. Train it like that.
- **`"kind": "real"`** only when the model is good enough to protect somebody. The app then stops saying "Basic checks only". A model for trying
  says `"stand-in"`.
- Another `version` for every other training.

The **cut-offs** say from which probability on something counts, one for each kind of answer. They are from 0.05 to below 1,
and get a new name when one changes.

## A speech model

It runs in the listener, not in the server. It needs a few lines of Python, because every speech model is called in another way:

1. Write a class with `name`, `version`, `kind` and `transcribe(sound) -> Heard` into a new file in `ai/edrak_ai/models/`. `SpeechModel` in
   `ai/edrak_ai/models/speech.py` says what goes in and out: 30 seconds of sound at most, words with their times and a confidence from 0 to 1. The cutting, the
   pauses, the provisional words of a call and the silence are done already.
2. Give it a name in `SPEECH` in `ai/edrak_ai/releases.py`, together with the finder of voices:
   `"whisper": lambda folder: (Recogniser(YourModel(folder), SileroVoices(folder / "silero_vad.onnx")),) * 2`. The two are for voice notes and for calls.
3. In `release.json`: `"speech": {"use": "whisper", "folder": "speech"}`. All its files lie in `speech/`, also `silero_vad.onnx`.
4. A new package goes into `ai/pyproject.toml`. Look whether it sends something to its maker: ONNX Runtime did, until it was switched off in
   `ai/edrak_ai/__init__.py`.

The listener needs its own copy of the folder `releases`, the same setting, and the key of the server (`listener_key` in
`server/src/edrak_server/config.py` on a laptop, `.env` on the public machine):

```powershell
$env:EDRAK_RELEASES_DIR = "releases"; $env:EDRAK_LISTENER_KEY = "the key"; uv run python -m edrak_listener.main
```

It takes the speech model of the release that the server uses, and follows when the server changes. While it loads, calls and voice notes show "Not
checked". A speech model that says `"stand-in"` hears nothing by itself.

## The other parts

| Part | What to do |
|---|---|
| Link model | A class with `lexical_risk`, and a name in `LINKS` in `ai/edrak_ai/releases.py`. The rules of today do not read its number, so it also needs a new rule pack |
| Pattern memory and Guardian | The same with `MEMORY`. Its answer `fail` stops a release from being used |
| Language detection | A part of the program: `ai/edrak_ai/standins/language.py`. Changing it is a change of the code |
| Rule pack | A **new** file next to `server/src/edrak_server/engine/rules.py`, with its name in `PACKS` there. Never change the copied one. `uv run pytest server/tests/golden` runs the golden set and every mutation for it. Then `"rule_pack": "its name"` in `release.json` |
| Masking rules | A part of the program. A release that was made for other masking rules is refused |

## Pass lines

A real model may go to testers when all of these hold. Write the result into `docs/PROGRESS.md`.

| Check | Command | Passes when |
|---|---|---|
| The answers have the right form | `tools/make_release.py` | Every slot says `ok` |
| Nothing that is "never" right, nothing private kept, in time | `tools/check_release.py r-…`, on the machine where the server will run | The last line is `Passes.`: no line under `WRONG`, a message 1.5 s at most, a stretch of a call 3 s at most |
| Everything else still works | `uv run pytest` | All pass |
| Real chats and calls | Two phones, as in `README.md`, "Real phones on the same Wi-Fi" | The warning of a chat comes within 1.5 s, that of a call within 3 s after the words |
| No private value is kept | After those chats: `uv run python -m edrak_server.scan` as in `docs/RUNBOOK.md`, "Looking for private values" | `private values: 0 found` |
| It is good enough | The measurements of the AI team, on data that the training never saw. Not the golden set: it is small, and everybody knows it | The team decides, in `docs/DECISIONS.md` |

The way without any model takes about 0.3 s in a chat. In a call it takes 0.8 s, and 0.5 s more for the pause that ends a sentence (30 phones and five
calls at the same time on a laptop, task 10.5). So the text model has about 1.2 s, and in a call speech and text together about 1.7 s. That holds
for the busy machine with five calls, not for one call alone.

`check_release.py` also lists answers that are "not as wanted, but allowed to happen". They do not stop a release. Read them.

## On the public machine

1. Copy the folder `r-…` into `/var/lib/edrak/releases` on the machine, readable for everybody (`chmod -R a+rX`), and into the folder of the listener.
2. Choose it with the command `release r-…` as in `docs/RUNBOOK.md`, "Commands of the team".
3. Look at `/v1/health`, then write to each other with two phones.
4. When something is wrong: `release back`. Open requests are kept in both directions.

A pilot server does not start with a stand-in text model, and does not change to one, unless `EDRAK_STAND_IN_TEXT=allow` is set.

## When it does not work

| What it says | Why |
|---|---|
| `this program does not know '…'` | The name after `use` is not in `ai/edrak_ai/releases.py` |
| `the tokenizer has no special token …` | The tag is missing in the tokenizer, or it is a normal word there |
| `the output … has … numbers` | The columns in `model.json` are not those of the ONNX file |
| `the output … is no probability` | Sigmoid or softmax is missing in the ONNX file |
| `The shared test failed` | Below it stands which slot, and which rule of the contract it breaks |
| `changed, missing or too many` | A file in the folder of a release was changed or not copied completely. Copy it again |
| `It needs the masking rules …` | The release was made with another version of the program. Make it again from its draft |
| `The text model of … is a stand-in` | On a pilot: choose a release with a real model |
| `/v1/health` still shows the old name | Look into the log of the server for `release_not_used`. The server and the command need the same database and the same `EDRAK_RELEASES_DIR` |
