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
EDRAK_QUEUE_KEY=$(key)
EDRAK_LISTENER_KEY=$(key)
LIVEKIT_API_SECRET=$(key)
EDRAK_MAIL_HOST=mail.example
EDRAK_MAIL_SECURITY=starttls
EDRAK_MAIL_USER=nobody
EDRAK_MAIL_PASSWORD=made-up
EOF
# A laptop with Docker Desktop has no journald.
export EDRAK_LOG_DRIVER=json-file
# Compose reads this path from the folder of its file.
export EDRAK_ENV_FILE=.check/env
compose=(docker compose -p edrak-check --env-file $work/env -f infra/docker-compose.pilot.yml)
trap '"${compose[@]}" down -v >/dev/null 2>&1; rm -rf $work' EXIT

# Some of GitHub's machines have a service of their own on 127.0.0.2:443, and Caddy wants the port on every address.
# There it takes only 127.0.0.1, which is all that this check asks.
if docker run --rm --network host postgres:18 cat /proc/net/tcp /proc/net/tcp6 | grep -E ':01BB [0-9A-F]+:[0-9A-F]+ 0A ' > /dev/null; then
  sed "s/^\tadmin off/&\n\tdefault_bind 127.0.0.1/; s/servers :443/servers 127.0.0.1:443/" infra/caddy/Caddyfile > $work/Caddyfile
  export EDRAK_CADDYFILE=.check/Caddyfile
  echo "note  something else has port 443 here, so Caddy listens on 127.0.0.1 only"
fi
# When a step fails: what these two said. Every name and key here is made up.
trap '"${compose[@]}" ps -a; "${compose[@]}" logs --tail 60 caddy livekit' ERR
"${compose[@]}" up -d --build --wait
# From inside the network of the machine, because on a laptop with Windows its ports are not reachable from outside.
docker run --rm -i --network host --entrypoint python edrak-server - < infra/check_pilot.py
"${compose[@]}" exec -T server python -m edrak_server.cli --member Check invites 1 > /dev/null
echo "All good."
