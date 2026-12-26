#!/usr/bin/env bash
# Runs in the container `backup` of the public machine (task 8.3). Once a day, after 01:00 UTC, it writes the database to
# /backups, encrypted for a key whose private half never lies on this machine. After 30 days a backup is deleted.
#
# Left out: what waits for a phone, with the voice notes, because backups may hold masked content only; and the sign-in
# codes, which are over long before anybody could need them.
#
#   backup.sh           goes on until it is stopped
#   backup.sh now       one backup
#   backup.sh deleted   only the list of deleted accounts
#   backup.sh list      shows that list
#   backup.sh raw FILE  shows a backup as it is, encrypted
#   backup.sh open FILE decrypts FILE with the private key /key and puts it into the database of PGDATABASE
set -euo pipefail
umask 077
cd /backups
DAYS=30
LIST=deleted-accounts.txt
home=$(mktemp -d)
trap 'rm -rf "$home"' EXIT
sealed() { gpg --batch --quiet --homedir "$home" "$@"; }

# A deletion must be repeated when an older backup comes back (rule R9), so the list lies beside the database and not
# only in it. Old and new lines together: a database that was just put back knows less than the list.
deleted() {
  touch $LIST
  psql -qAt -F ' ' -c "SELECT encode(account_hash, 'hex'), extract(epoch FROM done_at)::bigint FROM deleted_accounts" > "$home/new"
  sort -u $LIST "$home/new" | awk -v oldest=$(($(date +%s) - DAYS * 86400)) '$2 > oldest' > $LIST.part
  mv $LIST.part $LIST
}

backup() {
  local file=edrak-$(date -u +%F).dump.gpg
  pg_dump --format=custom --no-owner --exclude-table-data=delivery_queue --exclude-table-data=voice_notes \
    --exclude-table-data=email_codes | sealed --yes --trust-model always --recipient-file /etc/backup-key.asc --encrypt --output "$file.part"
  mv "$file.part" "$file"
  # The server looks at the age of this file, and tells the team when it is too old.
  [[ -d /mark ]] && touch /mark/backup
  echo "written: $file, $(stat -c %s "$file") bytes"
}

old() {
  local oldest file day
  oldest=$(date -u -d "-$DAYS days" +%F)
  for file in edrak-*.dump.gpg; do
    day=${file#edrak-}
    day=${day%.dump.gpg}
    if [[ -f $file && ! $day > $oldest ]]; then rm "$file" && echo "deleted: $file"; fi
  done
}

case ${1:-} in
now) deleted && backup && old ;;
deleted) deleted ;;
list) cat $LIST ;;
raw) cat "$2" ;;
open)
  # The passphrase comes in as the first line, so that it stands in no command and no variable of the machine.
  IFS= read -r passphrase
  sealed --import /key
  sealed --pinentry-mode loopback --passphrase-file <(printf '%s' "$passphrase") --decrypt "$2" | pg_restore --no-owner --exit-on-error --single-transaction --dbname "$PGDATABASE"
  ;;
*)
  while true; do
    deleted || echo "WRONG: the list of deleted accounts was not written"
    # The very first one at once, so that a missing key is seen while somebody is there.
    if [[ ! -f edrak-$(date -u +%F).dump.gpg ]] && { [[ $(date -u +%-H) -ge 1 ]] || ! compgen -G "edrak-*.dump.gpg" > /dev/null; }; then
      backup || echo "WRONG: no backup was written"
    fi
    old
    sleep 300 &
    wait $!
  done
  ;;
esac
