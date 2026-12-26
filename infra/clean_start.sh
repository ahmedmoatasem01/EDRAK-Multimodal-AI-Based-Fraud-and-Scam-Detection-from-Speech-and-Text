#!/usr/bin/env bash
# Empties the database of the public machine, for the start of the pilot (docs/RUNBOOK.md). From the main folder:
#   bash infra/clean_start.sh NAME
# NAME is your own name, for the list of the team's commands. All accounts, chats, warnings and invites go, also what waits
# for a phone. The settings, the certificates, the releases and the backups stay. A last backup is made before.
set -euo pipefail
[[ $# == 1 ]] || { sed -n '2,5p' "$0"; exit 1; }
member=$1
if [[ -n ${EDRAK_COMPOSE:-} ]]; then read -ra compose <<< "$EDRAK_COMPOSE"; else
  compose=(docker compose --env-file .env -f infra/docker-compose.pilot.yml)
fi
sql() { "${compose[@]}" exec -T postgres psql -v ON_ERROR_STOP=1 -qAtU edrak "$@"; }

"${compose[@]}" up -d --wait postgres
echo "Accounts now: $(sql -d edrak -c "SELECT count(*) FROM accounts"). All of them will be gone."
read -rp "Type EMPTY to go on: " answer < "${EDRAK_ASK:-/dev/tty}" && echo
[[ $answer == EMPTY ]] || { echo "Nothing was changed."; exit 1; }

release=$(sql -d edrak -c "SELECT release_id FROM releases WHERE active")
"${compose[@]}" run --rm --no-deps -T backup now
"${compose[@]}" stop server backup
sql -d postgres -c "DROP DATABASE edrak WITH (FORCE)" -c "CREATE DATABASE edrak"
"${compose[@]}" run --rm --no-deps -T migrate
# Nobody waits for these any more. The server makes a new key.
"${compose[@]}" run --rm --no-deps -T server sh -c 'rm -rf "$EDRAK_NOTE_DIR"/* "$EDRAK_QUEUE_KEY_DIR"/*'
# The same models as before.
if [[ -n $release ]]; then
  "${compose[@]}" run --rm --no-deps -T server python -m edrak_server.cli --member "$member" release "$release" ||
    echo "The release $release is not in use any more. Choose one (docs/RUNBOOK.md)."
fi
"${compose[@]}" up -d --wait
echo "The database is empty. Next: invites. Everybody who was here before deletes the app and installs it again."
