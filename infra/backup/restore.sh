#!/usr/bin/env bash
# Puts a backup back (docs/RUNBOOK.md, "Back up and restore"). On the public machine, from the main folder:
#   bash infra/backup/restore.sh NAME /var/backups/edrak/edrak-2026-12-26.dump.gpg /path/to/private-key.asc
# NAME is your own name, for the list of the team's commands. The database of now is replaced only after the backup was
# read completely.
set -euo pipefail
# Asks for the passphrase of the key.
[[ $# == 3 ]] || { sed -n '2,3p' "$0"; exit 1; }
member=$1 file=$(realpath "$2") key=$(realpath "$3")
[[ -f $file && -f $key ]] || { echo "The backup or the key is not there."; exit 1; }
if [[ -n ${EDRAK_COMPOSE:-} ]]; then read -ra compose <<< "$EDRAK_COMPOSE"; else
  compose=(docker compose --env-file .env -f infra/docker-compose.pilot.yml)
fi
sql() { "${compose[@]}" exec -T postgres psql -v ON_ERROR_STOP=1 -qU edrak -d postgres "$@"; }
folder=$(dirname "$file")

"${compose[@]}" up -d --wait postgres
read -rsp "Passphrase of the key (empty when it has none): " passphrase < "${EDRAK_ASK:-/dev/tty}" && echo
echo "Reading the backup. The server still runs…"
sql -c "SET client_min_messages = warning" -c "DROP DATABASE IF EXISTS edrak_restored WITH (FORCE)" -c "CREATE DATABASE edrak_restored"
"${compose[@]}" run --rm --no-deps -T -e PGDATABASE=edrak_restored -v "$folder:/from:ro" -v "$key:/key:ro" \
  backup open "/from/$(basename "$file")" <<< "$passphrase"
unset passphrase

"${compose[@]}" stop server
# What was deleted until now, if there still is a database that knows it.
"${compose[@]}" run --rm --no-deps -T backup deleted || echo "The database of now does not answer. The list in the folder counts."
"${compose[@]}" stop backup
sql -c "DROP DATABASE IF EXISTS edrak WITH (FORCE)" -c "ALTER DATABASE edrak_restored RENAME TO edrak"
trap 'echo "WRONG: the server stays off, because deleted accounts may be back. Mend it, then run this again."' ERR

"${compose[@]}" run --rm --no-deps -T migrate
"${compose[@]}" run --rm --no-deps -T backup list |
  "${compose[@]}" run --rm --no-deps -T server python -m edrak_server.cli --member "$member" after-restore
"${compose[@]}" up -d --wait
echo "The backup is back. Now delete the private key from this machine: shred -u $key"
