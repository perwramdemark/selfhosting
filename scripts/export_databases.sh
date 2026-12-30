#!/bin/bash
# Makes safe copies of all SQLite databases in the home folder, in db-dumps.
# Backrest picks up the copies in its nightly backup to dumbledore.
# The same script runs on houdini and copperfield. New apps are found automatically.
# Run from root's crontab, before Backrest starts (houdini 04:30, copperfield 03:30).
# Needs: apt install sqlite3
#
# On copperfield it also checks that Immich has made its own database dump.
#
# Optional settings in /home/<host>/scripts/.env (not committed):
#   NTFY_TOKEN
#     Token for sending the result to ntfy.
#   KUMA_PUSH_URL_EXPORT_DATABASES
#     Address of a push monitor in Uptime Kuma. It is called only if every
#     database was copied. If no call arrives in time, Kuma raises the alarm,
#     even if this script never started.
#     Put the address in quotes, because it contains "&".

HOST=$(hostname)
BASE="/home/$HOST"
SCRIPTS="$BASE/scripts"
DUMPS="$BASE/db-dumps"
LOG="$SCRIPTS/export_databases.log"
NTFY_TOPIC="https://ntfy.w8k.site/scripts"

# The copies contain secrets, so only root may read them
umask 077

# Optional settings, see the top of this file
[ -f "$SCRIPTS/.env" ] && source "$SCRIPTS/.env"

notify() {
  local headers=(-H "Tags: $HOST")
  [ -n "$NTFY_TOKEN" ] && headers+=(-H "Authorization: Bearer $NTFY_TOKEN")
  curl -fsS -m 10 -o /dev/null "${headers[@]}" -d "$1" "$NTFY_TOPIC"
}

fail() {
  echo "$(date): ERROR $1" | tee -a "$LOG" >&2
  notify "❌ Database export: $1"
  exit 1
}

# Every SQLite file starts with the same text, whatever the file is called.
# Left out: Immich (Postgres), Backrest's restored files, Syncthing's index
# (it is rebuilt), the arr apps' logs, and old copies made by the apps.
find_databases() {
  find "$BASE" -xdev \
    \( -path "$DUMPS" -o -path "$BASE/immich" -o -path "$BASE/backrest" \
       -o -path "$BASE/syncthing" -o -path "$BASE/ollama" -o -path "$BASE/romm" \) -prune -o \
    -type f -size +0 ! -name logs.db ! -name '*.bak*' ! -name '*.old' ! -name '*.backup' \
    -exec sh -c 'for f; do
      [ "$(head -c 15 "$f" | tr -d "\000")" = "SQLite format 3" ] && printf "%s\0" "$f"
    done' _ {} +
}

# Copies one database and checks the copy. The previous copy is kept on failure.
dump() {
  local src="$1" dst="$DUMPS/${1#"$BASE"/}" result
  local tmp="$dst.tmp"
  mkdir -p "$(dirname "$dst")" && rm -f "$tmp"
  sqlite3 -readonly "$src" ".timeout 30000" ".backup '$tmp'" >> "$LOG" 2>&1 || return 1
  result=$(sqlite3 "$tmp" "PRAGMA quick_check;" 2>&1)
  [ "$result" = "ok" ] || { echo "$src: $result" >> "$LOG"; return 1; }
  mv "$tmp" "$dst"
}

[ "$(id -u)" -eq 0 ] || { echo "Run as root" >&2; exit 1; }

# The log holds no secrets, so the host's own user owns it
touch "$LOG" && chown "$HOST:" "$LOG" && chmod 644 "$LOG"

command -v sqlite3 > /dev/null || fail "sqlite3 is not installed"

# Only one run at a time
exec 9<"$0"
flock -n 9 || fail "the previous run is still going"

mkdir -p "$DUMPS" && chmod 700 "$DUMPS" || fail "cannot create $DUMPS"

mapfile -d '' databases < <(find_databases)
[ "${#databases[@]}" -gt 0 ] || fail "found no databases in $BASE"

failed=()
for db in "${databases[@]}"; do
  dump "$db" || { rm -f "$DUMPS/${db#"$BASE"/}.tmp"; failed+=("${db#"$BASE"/}"); }
done

# Remove copies of databases that no longer exist. restic keeps the old versions.
find "$DUMPS" -type f -print0 | while IFS= read -r -d '' copy; do
  [ -e "$BASE/${copy#"$DUMPS"/}" ] || rm -f "$copy"
done

# Immich dumps its own database at 02:00. Raise the alarm if it has stopped.
if [ "$HOST" = copperfield ]; then
  [ -n "$(find "$BASE/immich/library/backups" -name '*.sql.gz' -size +0 -mmin -1440 2>/dev/null)" ] \
    || failed+=("Immich's own dump is missing or older than 24 hours")
fi

[ "${#failed[@]}" -eq 0 ] || fail "$(printf '%s; ' "${failed[@]}")see $LOG"

echo "$(date): OK, ${#databases[@]} databases" | tee -a "$LOG"
notify "✅ ${#databases[@]} databases exported on $HOST."
[ -n "$KUMA_PUSH_URL_EXPORT_DATABASES" ] && curl -fsS -m 10 -o /dev/null "$KUMA_PUSH_URL_EXPORT_DATABASES"
exit 0
