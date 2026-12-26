# Running EDRAK

For the team. How to set up a laptop stands in [README.md](../README.md).

## The public machine

One Linux machine runs everything with Docker: Caddy (TLS), the server, PostgreSQL, and LiveKit with its relay. The files are in
`infra/`. `bash infra/check_pilot.sh` starts the same thing on a laptop with made-up keys, asks it a few questions, and takes it away again.

### What is needed first

- A Linux machine with a public IPv4 address, Docker with Compose, 2 processors, 4 GB of memory and 40 GB of disk. Phase 6 may need more
  for the models. An address behind another router does not work for calls.
- Three names that point to that address, for example `edrak.example.com`, `calls.example.com` and `relay.example.com`.
- An email service that sends over SMTP with STARTTLS or TLS, and its entries for the domain (SPF and DKIM). Without them the codes land in spam.

### Open ports

Close everything else in the firewall of the provider, above all 5349, which speaks without TLS.

| Port | For |
|---|---|
| 22 TCP, only for the team | Working on the machine |
| 80 and 443 TCP, 443 UDP | The app, the certificates, and the relay for strict networks |
| 7881 TCP, 7882 UDP | The sound of calls |
| 3478 UDP | The relay |

### The first start

```
git clone <the repository> edrak && cd edrak
cp infra/pilot.env.example .env && chmod 600 .env
```

Tell the machine to keep its logs 30 days and no longer. Docker cannot do that by itself, so all logs go to the
log of the machine:

```
sudo mkdir -p /etc/systemd/journald.conf.d
printf '[Journal]\nStorage=persistent\nMaxFileSec=1day\nMaxRetentionSec=29day\nSystemMaxUse=2G\n' | sudo tee /etc/systemd/journald.conf.d/edrak.conf
sudo systemctl restart systemd-journald
```

A file of the log holds one day and goes as a whole, so no line gets older than 30 days.

Make the key of the backups on your **own** computer, not on the machine (section "Back up and restore"), and put its public half
into `/etc/edrak/backup-public-key.asc`. Without it the backups fail, and `edrak ps` shows `backup` as unhealthy.

Fill in `.env`. Each key gets its own `openssl rand -hex 32`. Then let the machine take in sound without gaps, and start:

```
echo "net.core.rmem_max=5000000" | sudo tee /etc/sysctl.d/90-edrak.conf && sudo sysctl --system
docker compose --env-file .env -f infra/docker-compose.pilot.yml up -d --build --wait
```

Without a real text model the server does not start, and its log says why. There are two ways:

- A release with a real model lies in `/var/lib/edrak/releases` ("Commands of the team", Releases). Choose it before the start, with
  `docker compose --env-file .env -f infra/docker-compose.pilot.yml run --rm server python -m edrak_server.cli --member NAME release r-…`.
- Or the team decides to begin with the stand-in, which knows a few words only: `EDRAK_STAND_IN_TEXT=allow` in `.env`. Every phone then
  shows "Basic checks only".

Then:

1. Open `https://EDRAK_DOMAIN/v1/health` in a browser. It says `"status":"ok"`, which release decides, and for each AI slot `real` or
   `stand-in`.
2. Make invites (below) and sign up with a real address. The email must arrive, and not in spam.
3. Write `https://EDRAK_DOMAIN` into `app/config/pilot.json` as `EDRAK_SERVER_URL`, and build the pilot app.
4. Two phones on mobile data write to each other.

For pushes, put the files of the README ("Signing and Firebase") into `/etc/edrak` on the machine, readable for the user 10001
(`sudo chown 10001 /etc/edrak/* && sudo chmod 400 /etc/edrak/*`), name them in `.env` as `/etc/edrak/...`, and start again.

### Keys

- Keep a copy of `.env` in a safe place outside the machine. **Never change these in a running system without a reason:** a new
  `EDRAK_HASH_KEY` or `EDRAK_TOKEN_KEY` signs everybody out.
- **The keys of the queue** close messages and voice notes that wait for a phone. The server makes them itself, in a volume that only
  its own user and only its own container can read. Every 30 days there is a new one, and after 60 days a key is destroyed. They are in
  no backup, and that is on purpose. So on a new machine, or when the volume is lost, what still waited is lost, and everything else
  goes on. Never copy them. When somebody else may have read them: `edrak exec server sh -c 'rm -f /var/lib/edrak/keys/*'` and
  `edrak restart server`; what waits is lost.
- Who has left the team, or lost a laptop: take their SSH key off the machine the same day, and change `.env` when they had a copy.

### Who can see what

Every command of the team is written to `admin_actions` with the name, the time and a hash of the account's id, and kept for a year. No
command shows a message. **What remains:** whoever controls the machine (root, or anybody who may use Docker there) can read the keys of
the queue in the memory of the server, and with them what is waiting at that moment, at most 30 days of messages to phones that were away.
They could also change the program. Nothing on one machine can prevent that. So only two people of the team get SSH, each with a key of
their own and a passphrase, no password sign-in, and nobody works there alone without telling the other. Messages that arrived already
are not on the server, only their masked cards.
- `POSTGRES_PASSWORD` counts only at the first start. Changing it later also needs `ALTER USER` in the database.

### Every day

In these lines `edrak` stands for `docker compose --env-file .env -f infra/docker-compose.pilot.yml`.

| What | Command |
|---|---|
| A new version | `git pull`, then `edrak up -d --build --wait`. The tables are brought up to date first. Phones connect again by themselves |
| How is it? | `edrak ps` |
| What happened? | `edrak logs --since 1h server`. No text, email or address of a phone stands there |
| Stop | `edrak down`. **Never with `-v`: that deletes the database** |
| The commands below | `edrak exec server python -m edrak_server.cli --member NAME COMMAND` |

### The start of the pilot

Until the first tester comes, the machine is full of the team's own tries. Then, on one day:

1. `git pull`, and a new version as above. `git log -1` shows what runs. Do not change the version during the pilot without a reason.
2. `bash infra/clean_start.sh NAME`. It makes a last backup, asks for a word, and empties the database. Settings, certificates, releases
   and backups stay.
3. `edrak ps`: every line says `healthy`, except `migrate`, which has ended. `https://EDRAK_DOMAIN/v1/health` says `"status":"ok"` and the right release.
4. The alarms reach somebody: `edrak stop livekit`, wait 3 minutes, and the mailbox of the team gets an email. `edrak up -d --wait`, and
   about 6 minutes later the next one says that it works again.
5. The other computer fetched a backup (below).
6. Make the invites, one for each tester, and write down who looks at the mailbox on which day.

### When an alarm comes

The server looks after itself every minute. What is wrong for 2 minutes goes to the mailbox `EDRAK_TEAM_EMAIL`, once, and again every day while
it lasts. When it was right for 5 minutes, one more email says so. The email holds no names and no text.

| The email says | What to do |
|---|---|
| Messages are not checked | The phones show "Not checked" already. `edrak logs --since 1h server`: a line with `engine_failed` or `release_not_used`. After a change of the release: `release back` |
| Messages wait for the check longer than 10 minutes | The engine is too slow or hangs. `edrak restart server`: it goes on where it stopped, nothing is lost |
| No listener is there | Look at the computer of the listener. Does it run, and does it have the key and the address of the server? |
| LiveKit does not answer | `edrak logs --since 1h livekit`, then `edrak up -d livekit` |
| The database does not answer | `edrak ps`, `edrak logs --since 1h postgres`. Often the disk is full |
| There is no backup of the last day | `edrak logs --since 2d backup`. Often the public key is missing or the disk is full |
| The disk is nearly full | `df -h`, then `docker system df`. `docker image prune` takes away the images of old versions. Never delete a volume |
| The last email could not be sent | Look at the email service: is it paid, is the password still right? Meanwhile nobody new can sign in |
| More than 20 errors in one hour | `edrak logs --since 1h server`, and look for `"level": "ERROR"` |

**When the machine itself is dead** it cannot send an email. So GitHub looks from outside every 15 minutes: `.github/workflows/watch.yml`. Turn
it on with the repository variable `EDRAK_DOMAIN` (GitHub, Settings, Secrets and variables, Actions, Variables). When a run fails, GitHub sends an email to
whoever changed the workflow last. That person must have emails about failed runs switched on. The variable and the runs are public, so everybody
can read the address of the server there. GitHub can be late, and stops after 60 days without a commit.

## Back up and restore

Every night after 01:00 UTC the container `backup` writes the whole database to `/var/backups/edrak`, one encrypted file a day, and
deletes it after 30 days. Three things are left out: messages and voice notes that wait for a phone, and sign-in codes. Beside the
backups lies `deleted-accounts.txt`, the hashes of the accounts that were deleted in the last 30 days, never more than 5 minutes old.

**The key.** Two members of the team make it once, together, on a computer of their own, and choose a passphrase:

```
gpg --quick-gen-key "EDRAK backups" rsa3072 encrypt never
gpg --armor --export "EDRAK backups" > backup-public-key.asc
gpg --armor --export-secret-keys "EDRAK backups" > backup-private-key.asc
```

Only the public half goes to the machine. The private half and the passphrase stay with two people, in two places. **Without them
no backup can ever be read.** Whoever breaks into the machine cannot read the backups either.

**A copy elsewhere.** When the disk of the machine dies, the backups on it are gone too. So another computer of the team fetches the
folder every day. `--delete` matters: without it the copies would live longer than 30 days.

```
rsync -a --delete root@EDRAK_DOMAIN:/var/backups/edrak/ ~/edrak-backups/
```

**Every month: try it.** On a laptop, with Docker: `bash infra/check_pilot.sh` makes a backup and brings it back. And look at the
newest real file: `edrak logs backup` says when it was written and how large it is.

**Bringing one back.** Everything that happened after that night is lost: names, blocks, new accounts, messages that waited. The chats
on the phones stay. Everybody may have to sign in again. Keep the old `.env`: with another `EDRAK_HASH_KEY` nobody can sign in,
and deleted accounts would come back.

1. Copy the private key to the machine, into `/root`.
2. `bash infra/backup/restore.sh NAME /var/backups/edrak/edrak-2026-12-26.dump.gpg /root/backup-private-key.asc`, with your own name.
   It reads the backup into a second database first, so a wrong key or a broken file changes nothing. Then it deletes again the
   accounts that were deleted after that night, and lets the numbers of messages and warnings go on above those that the phones know.
   On a new machine, put `deleted-accounts.txt` from the copy into the folder of the backups before.
3. `shred -u /root/backup-private-key.asc`.
4. Open the app on two phones and send a message.

## Looking for private values

No card, code, password, ID, phone number or email may stand in the database, a log or a file, except the account's own email and the
names (SEC-01). Two checks look for them:

- **In CI**, `infra/check_pilot.sh` says made-up private values to the whole public setup, in the chat and in the wrong places, and then
  looks for them in every table, every log, the voice notes and a backup that it opens. The tests of the server and the listener do the
  same with a voice note and a call.
- **On the machine**, once a week and after every update: `bash infra/scan.sh`. It looks for everything with the shape of a private
  value and takes about a minute. The last line of each part must say `0 found`.

On the computer of the listener, with the file or folder where its output goes:
`uv run python -m edrak_server.scan files listener.log`. The listener itself writes no file.

**When it finds something,** it says the table or the line and the kind, never the value. Then: stop the server when new ones keep
coming, find the rule of the masking that missed it (`server/src/edrak_server/engine/masking.py`) and mend it with a test, and delete the
rows. The backups hold the value for up to 30 days, so delete those that were written since, or keep the fact in the incident notes.

## Commands of the team

They work on the database of the settings (`EDRAK_DATABASE_URL`), so on a laptop without settings they work on the
laptop's own. From the main folder, on the public machine as in the table above:

```
uv run python -m edrak_server.cli --member NAME COMMAND
```

`NAME` is your own name. Every command is written to the table `admin_actions` with your name, the time and a keyed hash
of the account's id, never the email. A command that was refused changed nothing and is not written down.

| What | Command |
|---|---|
| Make 5 invites that work for 14 days | `invites 5` |
| Make 5 invites that work for 30 days | `invites 5 --days 30` |
| Look at an account | `show` |
| Mark a verified business with its official sites | `verify --sites bank.com.eg bank.example` |
| Take the mark away | `unverify` |
| Read the open reports | `reports` |
| The reports about an account are done, and it stays open | `close-reports` |
| Close an account and sign its phone out. Its reports are done too | `suspend` |
| Open it again. The person signs in as usual | `restore` |
| The releases of the AI team that are there, and which one is in use | `releases` |
| Use another release. The server goes on running, and takes it within a few seconds | `release r-1a2b3c4d5e` |
| Go back to the one before it | `release back` |
| Go back to the stand-ins of the program | `release own` |
| The numbers of the pilot for O1, O4 and O5 | `pilot-report --since 2027-03-01` |
| Delete an account for ever. It asks you to type DELETE | `delete` |

**Reports.** Look at them every day; Apple asks for an answer within 24 hours. With `EDRAK_TEAM_EMAIL` in `.env` that mailbox hears that
one is waiting, once an hour at most. `reports` shows for each account how many people reported it, why, and in how many of its chats
EDRAK warned the other person. Nobody in the team can read a message, and the list does not say who reported. So decide like this:
several people, or one and warnings in several chats: `suspend`. Only one report and no warnings: `close-reports`, and look again when
the next one comes. The phone shows "This account is suspended" within 30 seconds, and nobody can sign in to it. A mistake is taken
back with `restore`.

**The report of the pilot** only counts. It holds no text, no name and no id, so it may go into the thesis. `--json` gives it to a program.

- Make it on the last day of the pilot and keep it, and once a week before that. What EDRAK found is deleted after 90 days, and with an account
  everything about it.
- For O4 the person who plays the victim opens the test payment (the plus beside the text field in the pilot app) and taps "Pay" or "Send" at the
  moment that the script says, whatever EDRAK shows. One tap is one acted scam. It counts as warned when a warning was on the screen after the last
  tap in this chat and before this one.
- For O5 a call warning is timed from the last word that asks to the moment in which the card is on the screen. The app uses the clock of the
  server for it, and is right to about 0.2 seconds.
- Not in the report: crashes of the app, what people understood, and the word error rate. Write them down by hand.

**Releases.** A release is one folder with all models, cut-offs and names of the rules (`docs/AI_PLUGIN_GUIDE.md`). Copy it into
`/var/lib/edrak/releases` on the machine, and into the folder of the listener. The command loads it first and compares every file
with its SHA-256, so a wrong one changes nothing. Open requests are kept. `https://EDRAK_DOMAIN/v1/health` shows the release that decides
now. "The one before it" is the one that it replaced when it was first used. While the speech model changes, calls and voice notes show
"Not checked" for a moment.

**Which account?** The command asks for the email. Do not type an email into the command itself: the terminal keeps every
command. If you know the account id, it may stand right after the command: `suspend 0cb344bc-…`.

**Invites** are shown once, because only their keyed hashes are saved. Each works for one new account. Send them to one
person each, not to a group.

**A verified business** gets the mark in every chat and call, and its sites count as official when links are checked. So
before `verify`:

1. Check that the account belongs to the company: ask over a number or an address that stands on its official site, not
   one that the account gave you.
2. Write only the site that the company owns, such as `bank.com.eg`. It includes `www.bank.com.eg`. The command refuses
   endings that many people share, such as `com.eg` or `github.io`.
3. `verify` replaces the whole list, so name all sites each time.

**Deleting** closes the account at once. Within an hour everything of it is deleted, in the chats of the other people on the
server too, and the email is free again. What stays: the chats on the phones of the others, a hash of the account's id for 30
days, and the encrypted backups for 30 days. If a list or an export for the pilot report holds rows of this account, delete
them there by hand.
