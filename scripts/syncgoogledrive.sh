#!/bin/bash
# Fetches Google Drive to the NAS disk. Backrest then backs it up to dumbledore,
# and restic keeps the older versions.
# Run from houdini's crontab, before Backrest starts its cloud-apps plan at 04:45.
#
# Optional settings in /home/houdini/scripts/.env (not committed):
#   NTFY_TOKEN
#     Token for sending the result to ntfy.
#   KUMA_PUSH_URL_SYNCGOOGLEDRIVE
#     Address of a push monitor in Uptime Kuma. It is called only after a
#     successful sync. If no call arrives in time, Kuma raises the alarm,
#     even if this script never started.
#     Put the address in quotes, because it contains "&".

SCRIPTS=/home/houdini/scripts
NAS=/srv/dev-disk-by-uuid-0690e9fe-6a27-4996-832c-be833cab6446
HA_FOLDER="Home Assistant Snapshots"
LOG="$SCRIPTS/rclone.log"
NTFY_TOPIC="https://ntfy.w8k.site/scripts"

# Optional settings, see the top of this file
[ -f "$SCRIPTS/.env" ] && source "$SCRIPTS/.env"

notify() {
  local headers=(-H "Tags: houdini")
  [ -n "$NTFY_TOKEN" ] && headers+=(-H "Authorization: Bearer $NTFY_TOKEN")
  curl -fsS -m 10 -o /dev/null "${headers[@]}" -d "$1" "$NTFY_TOPIC"
}

fail() {
  echo "$(date): ERROR Google Drive: $1" | tee -a "$LOG" >&2
  notify "❌ Google Drive sync: $1"
  exit 1
}

# Never write to the system disk if the NAS disk is not mounted
mountpoint -q "$NAS" || fail "the NAS disk is not mounted"

# Only one run at a time
exec 9<"$0"
flock -n 9 || fail "the previous run is still going"

# Aborts if it would delete more than --max-delete files.
# Home Assistant's backups are left out here and fetched below.
/usr/bin/rclone sync mygoogledrive:/ "$NAS/GoogleDrive" \
  --exclude "/$HA_FOLDER/**" \
  --max-delete 500 \
  --log-file="$LOG" --log-level NOTICE \
  || fail "rclone failed, see $LOG"

# Home Assistant gives several backups the same name, and sync only fetches one of
# those. So find the newest one and fetch it by its ID. restic keeps older versions.
newest=$(/usr/bin/rclone lsf --files-only --format ti --separator "|" \
  --log-file="$LOG" --log-level NOTICE "mygoogledrive:/$HA_FOLDER" | sort | tail -n 1)
[ -n "$newest" ] || fail "found no Home Assistant backup in Google Drive"

HA_FILE="$NAS/GoogleDrive/$HA_FOLDER/home-assistant-latest.tar"
mkdir -p "$(dirname "$HA_FILE")"
rm -f "$HA_FILE.part"
/usr/bin/rclone backend copyid mygoogledrive: "${newest#*|}" "$HA_FILE.part" \
  --log-file="$LOG" --log-level NOTICE \
  && tar -tf "$HA_FILE.part" > /dev/null 2>> "$LOG" \
  && mv -f "$HA_FILE.part" "$HA_FILE" \
  || fail "could not fetch the Home Assistant backup, see $LOG"

echo "$(date): Google Drive OK, Home Assistant backup from ${newest%%|*}"
notify "✅ Google Drive synced to the NAS disk."
[ -n "$KUMA_PUSH_URL_SYNCGOOGLEDRIVE" ] && curl -fsS -m 10 -o /dev/null "$KUMA_PUSH_URL_SYNCGOOGLEDRIVE"
exit 0
