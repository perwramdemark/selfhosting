#!/bin/bash
# Exports Paperless (documents and database) to paperless/export on copperfield.
# Backrest picks up the export in its nightly backup to dumbledore.
# Run from copperfield's crontab, before Backrest starts at 03:30.
#
# Optional settings in /home/copperfield/scripts/.env (not committed):
#   NTFY_TOKEN
#     Token for sending the result to ntfy.
#   KUMA_PUSH_URL_EXPORT_PAPERLESS
#     Address of a push monitor in Uptime Kuma. It is called only after a
#     successful export. If no call arrives in time, Kuma raises the alarm,
#     even if this script never started.
#     Put the address in quotes, because it contains "&".

SCRIPTS=/home/copperfield/scripts
CONTAINER=paperless-webserver-1
LOG="$SCRIPTS/paperless_export.log"
NTFY_TOPIC="https://ntfy.w8k.site/scripts"

# Optional settings, see the top of this file
[ -f "$SCRIPTS/.env" ] && source "$SCRIPTS/.env"

notify() {
  local headers=(-H "Tags: copperfield")
  [ -n "$NTFY_TOKEN" ] && headers+=(-H "Authorization: Bearer $NTFY_TOKEN")
  curl -fsS -m 10 -o /dev/null "${headers[@]}" -d "$1" "$NTFY_TOPIC"
}

fail() {
  echo "$(date): ERROR $1" | tee -a "$LOG" >&2
  notify "❌ Paperless export: $1"
  exit 1
}

# Only one run at a time
exec 9<"$0"
flock -n 9 || fail "the previous run is still going"

docker exec "$CONTAINER" document_exporter ../export --delete --compare-json --no-progress-bar >> "$LOG" 2>&1 \
  || fail "the export failed, see $LOG"

# The import needs this file
docker exec "$CONTAINER" test -s ../export/manifest.json \
  || fail "the export has no manifest.json, so it cannot be restored"

echo "$(date): OK" | tee -a "$LOG"
notify "✅ Paperless exported on copperfield."
[ -n "$KUMA_PUSH_URL_EXPORT_PAPERLESS" ] && curl -fsS -m 10 -o /dev/null "$KUMA_PUSH_URL_EXPORT_PAPERLESS"
exit 0
