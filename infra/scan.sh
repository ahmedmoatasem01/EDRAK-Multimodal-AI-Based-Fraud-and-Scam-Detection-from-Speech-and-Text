#!/usr/bin/env bash
# Looks for private values on the public machine: in the database, in 30 days of logs, and in the voice notes that wait.
# From the main folder: bash infra/scan.sh. docs/RUNBOOK.md says when. It ends with an error when it found something.
set -uo pipefail
export MSYS_NO_PATHCONV=1 # Git Bash on Windows
if [[ -n ${EDRAK_COMPOSE:-} ]]; then read -ra compose <<< "$EDRAK_COMPOSE"; else
  compose=(docker compose --env-file .env -f infra/docker-compose.pilot.yml)
fi
bad=0
# With --known the values themselves come from a file in the container. Only the check on a laptop does that.
scan() { "${compose[@]}" exec -T server python -m edrak_server.scan ${EDRAK_KNOWN:+--known "$EDRAK_KNOWN"} "$@" || bad=1; }
echo "database"; scan database
echo "logs"; "${compose[@]}" logs --no-color --no-log-prefix 2>&1 | scan text
echo "voice notes"; scan files /var/lib/edrak/notes
exit $bad
