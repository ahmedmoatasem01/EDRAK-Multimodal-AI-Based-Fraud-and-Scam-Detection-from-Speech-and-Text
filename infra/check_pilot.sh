#!/usr/bin/env bash
# Starts everything of the public machine here, with made-up keys and names, asks it a few questions, and takes it away
# again. From the main folder: bash infra/check_pilot.sh
# It uses a project of its own, but the same ports, so not on the public machine itself.
set -euo pipefail
export MSYS_NO_PATHCONV=1 # Git Bash on Windows
work=infra/.check
mkdir -p $work
key() { openssl rand -hex 32; }
cat > $work/env <<EOF
EDRAK_DOMAIN=edrak.localhost
LIVEKIT_DOMAIN=calls.localhost
TURN_DOMAIN=turn.localhost
ACME_EMAIL=nobody@mail.example
POSTGRES_PASSWORD=$(key)
EDRAK_HASH_KEY=$(key)
EDRAK_TOKEN_KEY=$(key)
EDRAK_LISTENER_KEY=$(key)
LIVEKIT_API_SECRET=$(key)
EDRAK_MAIL_HOST=mail.example
EDRAK_MAIL_SECURITY=starttls
EDRAK_MAIL_USER=nobody
EDRAK_MAIL_PASSWORD=made-up
EDRAK_RELEASES=.check/releases
EOF
mkdir -p $work/releases
# A laptop with Docker Desktop has no journald.
export EDRAK_LOG_DRIVER=json-file
# Compose reads this path from the folder of its file.
export EDRAK_ENV_FILE=.check/env
compose=(docker compose -p edrak-check --env-file $work/env -f infra/docker-compose.pilot.yml)
backup() { "${compose[@]}" run --rm --no-deps -T backup "$@"; }
# The files of the backups belong to root, so the container deletes them.
trap '"${compose[@]}" run --rm --no-deps -T --entrypoint bash backup -c "rm -rf /backups/*" >/dev/null 2>&1
  "${compose[@]}" down -v >/dev/null 2>&1; rm -rf $work' EXIT

# The keys of the backups. The private one never lies on the real machine.
mkdir -p $work/backups
docker run --rm postgres:18 bash -c '
  export GNUPGHOME=$(mktemp -d)
  gpg --batch --quiet --passphrase "made up" --quick-gen-key backup@edrak.example rsa3072 encrypt never 2>/dev/null
  gpg --batch --pinentry-mode loopback --passphrase "made up" --export-secret-keys --armor; echo "=== public ==="; gpg --export --armor' > $work/keys
sed '/^=== public ===$/,$d' $work/keys > $work/private.asc
sed '1,/^=== public ===$/d' $work/keys > $work/public.asc
export EDRAK_BACKUP_KEY=.check/public.asc EDRAK_BACKUP_DIR=.check/backups

"${compose[@]}" build --quiet
"${compose[@]}" up -d --wait postgres migrate > /dev/null 2>&1 || true
said=$("${compose[@]}" run --rm -T server 2>&1) && { echo "WRONG it starts with a stand-in"; exit 1; }
[[ $said == *"The server does not start. The text model of r-"* ]] || { echo "WRONG another reason: $said"; exit 1; }
echo "ok    without a real text model it does not start"
# ONNX Runtime sends events about its use, unless it is told not to. It complains when it cannot keep its id.
said=$("${compose[@]}" run --rm --no-deps -T server python -c "import edrak_ai.models.text_onnx" 2>&1)
[[ $said != *elemetry* ]] || { echo "WRONG ONNX Runtime wants to send something"; exit 1; }
echo "ok    ONNX Runtime sends nothing to its maker"
echo "EDRAK_STAND_IN_TEXT=allow" >> $work/env
# Some of GitHub's machines have a service of their own on 127.0.0.2:443, and Caddy wants the port on every address.
# There it takes only 127.0.0.1, which is all that this check asks.
if docker run --rm --network host postgres:18 cat /proc/net/tcp /proc/net/tcp6 | grep -E ':01BB [0-9A-F]+:[0-9A-F]+ 0A ' > /dev/null; then
  sed "s/^\tadmin off/&\n\tdefault_bind 127.0.0.1/; s/servers :443/servers 127.0.0.1:443/" infra/caddy/Caddyfile > $work/Caddyfile
  export EDRAK_CADDYFILE=.check/Caddyfile
  echo "note  something else has port 443 here, so Caddy listens on 127.0.0.1 only"
fi
# When a step fails: what these two said. Every name and key here is made up.
trap '"${compose[@]}" ps -a; "${compose[@]}" logs --tail 60 caddy livekit' ERR
"${compose[@]}" up -d --wait
# From inside the network of the machine, because on a laptop with Windows its ports are not reachable from outside.
# It reads the packets, so it must be root there.
docker run --rm -i --network host --user root --cap-add NET_RAW --entrypoint python edrak-server - < infra/check_pilot.py
"${compose[@]}" exec -T server python -m edrak_server.cli --member Check invites 1 > /dev/null

# --- Nothing private is kept (task 8.6) ---
"${compose[@]}" exec -T server sh -c "cat > /tmp/private.py" < infra/check_private.py
"${compose[@]}" exec -T server sh -c "python /tmp/private.py values > /tmp/known"
people=$("${compose[@]}" exec -T server python /tmp/private.py people | tail -1)
docker run --rm -i --network host --entrypoint python edrak-server - talk "$people" < infra/check_private.py
export EDRAK_COMPOSE="${compose[*]}"
nothing() {
  local said
  said=$("${@:2}" 2>&1) || { echo "WRONG $1"; echo "$said" | grep -v "^\(database\|logs\|voice\)" | tail -5; exit 1; }
  [[ $said == *"private values: 0 found"* ]] || { echo "WRONG $1: it did not look"; exit 1; }
  echo "ok    $1"
}
nothing "no private value by its shape in the database, the logs and the voice notes" bash infra/scan.sh
EDRAK_KNOWN=/tmp/known nothing "none of the values that were said" bash infra/scan.sh
# The key of the queue lies only where the server's own user can read it (task 8.7).
keys=/var/lib/edrak/keys
is() { [[ $2 == "$3" ]] && echo "ok    $1" || { echo "WRONG $1: $2"; exit 1; }; }
is "only the server's own user can read the key of the queue" \
  "$("${compose[@]}" exec -T server sh -c "stat -c '%a %U' $keys $keys/* | tr '\n' ' '")" "700 edrak 400 edrak "
is "no other container has it" "$(docker ps -q --filter label=com.docker.compose.project=edrak-check |
  xargs docker inspect --format '{{.Name}} {{range .Mounts}}{{.Destination}} {{end}}' | grep -c $keys)" 1
"${compose[@]}" exec -T server sh -c "cat $keys/* >> /tmp/known"
is "it stands in no setting" "$(docker ps -q --filter label=com.docker.compose.project=edrak-check |
  xargs docker inspect | grep -c "$("${compose[@]}" exec -T server sh -c "cat $keys/*")" || true)" 0
# The whole database as text, with the queue and the tables that the scan leaves out.
known() { "${compose[@]}" exec -T server python -m edrak_server.scan --known /tmp/known text; }
dump() { "${compose[@]}" exec -T postgres pg_dump -U edrak "$@" edrak | known; }
nothing "none of them, and no key, in all of the tables" dump
# So that nothing found means nothing there.
if echo "it is 4111-1111 11111111" | known > /dev/null; then echo "WRONG the scan is blind"; exit 1; fi
backup now
opened() {
  "${compose[@]}" run --rm --no-deps -T -v "$PWD/$work:/from:ro" --entrypoint bash backup -c '
    export GNUPGHOME=$(mktemp -d); gpg --batch --quiet --pinentry-mode loopback --passphrase "made up" --import /from/private.asc
    gpg --batch --quiet --pinentry-mode loopback --passphrase "made up" --decrypt /from/backups/edrak-*.dump.gpg | pg_restore -f -' 2> /dev/null
}
[[ $(opened | grep -c "COPY public.cards") == 1 ]] || { echo "WRONG the backup was not opened"; exit 1; }
in_backup() { opened | known; }
nothing "none of them, and no key, in a backup that was opened" in_backup
unset EDRAK_COMPOSE
sql() { "${compose[@]}" exec -T postgres psql -v ON_ERROR_STOP=1 -qAtU edrak -d edrak "$@"; }
for one in Horizon Mona; do sql -c "UPDATE accounts SET status = 'deleting' WHERE display_name = '$one'"; done
delete_the_closed() {
  "${compose[@]}" exec -T server python - <<'PY'
import asyncio
from edrak_server.api.parts import Services
from edrak_server.config import load_settings


async def run() -> None:
    services = Services(load_settings())
    await services.deletion.run(services.now())
    await services.close()


asyncio.run(run())
PY
}
delete_the_closed
sql -c "TRUNCATE deleted_accounts"

# --- A backup comes back (task 8.3) ---
stays=11111111-1111-1111-1111-111111111111 goes=22222222-2222-2222-2222-222222222222
sql -c "INSERT INTO accounts (account_id, email) VALUES ('$stays', 'stays@mail.example'), ('$goes', 'goes@mail.example')" \
  -c "INSERT INTO delivery_queue (item_id, recipient_account_id, kind, payload, key_id, expires_at)
      VALUES (gen_random_uuid(), '$stays', 'message', 'closed', 'a key', now() + interval '1 day')" \
  -c "INSERT INTO email_codes (code_id, email, code_hash, expires_at) VALUES (gen_random_uuid(), 'stays@mail.example', 'x', now())"
# One from the start is there already. This one has the two accounts.
backup now
file=$(ls $work/backups/edrak-*.dump.gpg)
is "nobody can read the backup" "$(docker run --rm -i postgres:18 grep -c 'mail.example\|PGDMP' < <(backup raw "$(basename "$file")") || true)" 0
# After the backup one account is deleted, and the other one gets a name.
sql -c "UPDATE accounts SET status = 'deleting' WHERE account_id = '$goes'" -c "UPDATE accounts SET display_name = 'New' WHERE account_id = '$stays'"
delete_the_closed
is "the account is deleted" "$(sql -c "SELECT count(*) FROM accounts")" 1
echo "wrong" > $work/passphrase
if EDRAK_COMPOSE="${compose[*]}" EDRAK_ASK=$work/passphrase bash infra/backup/restore.sh Check "$file" $work/private.asc 2> /dev/null; then exit 1; fi
is "a wrong passphrase changes nothing" "$(sql -c "SELECT count(*) FROM accounts")" 1
echo "made up" > $work/passphrase
EDRAK_COMPOSE="${compose[*]}" EDRAK_ASK=$work/passphrase bash infra/backup/restore.sh Check "$file" $work/private.asc
is "the backup is back, and the deleted account is deleted again" "$(sql -c "SELECT email, display_name FROM accounts")" "stays@mail.example|"
is "it holds nothing that waited for a phone, and no code" \
  "$(sql -c "SELECT (SELECT count(*) FROM delivery_queue) + (SELECT count(*) FROM email_codes)")" 0
is "the server runs with it" "$(sql -c "SELECT command FROM admin_actions ORDER BY action_id DESC LIMIT 1")" after-restore

# --- The team hears when something is wrong, and the pilot begins with an empty database (task 10.1) ---
is "the server sees that there is a backup" \
  "$("${compose[@]}" exec -T server sh -c 'find "$EDRAK_BACKUP_MARK" -mmin -60 | wc -l')" 1
look() {
  "${compose[@]}" exec -T server python - <<'PY'
import asyncio
from edrak_server.api.parts import Services
from edrak_server.config import load_settings


async def run() -> None:
    services = Services(load_settings())
    names = [name for name in services.alarms._looks if name != "checking"]
    found = [await services.alarms._is_wrong(name, services.alarms._looks[name]) for name in names]
    print("wrong:", *[name for name, bad in zip(names, found) if bad])
    await services.close()


asyncio.run(run())
PY
}
# LiveKit cannot be asked here: its name leads to no real machine.
is "nothing else is wrong" "$(look)" "wrong: calls"
"${compose[@]}" stop postgres > /dev/null 2>&1
is "a database that is away is noticed" "$(look)" "wrong: database calls"
"${compose[@]}" up -d --wait > /dev/null 2>&1
echo "no" > $work/answer
if EDRAK_COMPOSE="${compose[*]}" EDRAK_ASK=$work/answer bash infra/clean_start.sh Check > /dev/null 2>&1; then exit 1; fi
is "without the word nothing is emptied" "$(sql -c "SELECT count(*) FROM accounts")" 1
echo "EMPTY" > $work/answer
EDRAK_COMPOSE="${compose[*]}" EDRAK_ASK=$work/answer bash infra/clean_start.sh Check
is "the database is empty" "$(sql -c "SELECT (SELECT count(*) FROM accounts) + (SELECT count(*) FROM invites)")" 0
is "the release stayed" "$(sql -c "SELECT string_agg(command, ' ') FROM admin_actions")" release
is "the server runs with a new key" \
  "$("${compose[@]}" exec -T server sh -c "ls $keys | wc -l"; "${compose[@]}" exec -T server python -c "
import urllib.request as r; print(r.urlopen('http://127.0.0.1:8000/v1/health').read().decode()[:14])")" "1
{\"status\":\"ok\""
echo "All good."
