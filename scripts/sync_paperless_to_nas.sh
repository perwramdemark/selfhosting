#!/bin/bash
# Exports Paperless on copperfield (documents and database) and pulls the export
# to the NAS disk. From there, OMV's Rsync job carries it on to dumbledore.
# Run from root's crontab on houdini, before that job starts at 05:30.

HOST="copperfield@192.168.1.11"
EXPORT_KEY=/root/.ssh/paperless_export   # may only start the export
COPY_KEY=/root/.ssh/paperless_backup     # may only read the export folder
NAS=/srv/dev-disk-by-uuid-0690e9fe-6a27-4996-832c-be833cab6446
BACKUPS="$NAS/houdini/backups"
DEST="$BACKUPS/paperless"
DELETED="$NAS/paperless-deleted"         # deleted and replaced files, kept for KEEP_DAYS
KEEP_DAYS=30
MAX_DELETE=500
LOG=/home/houdini/scripts/paperless_sync.log
NTFY_TOPIC="https://ntfy.w8k.site/scripts"

# Optional: NTFY_TOKEN. Not committed.
[ -f /home/houdini/scripts/.env ] && source /home/houdini/scripts/.env

notify() {
  local auth=()
  [ -n "$NTFY_TOKEN" ] && auth=(-H "Authorization: Bearer $NTFY_TOKEN")
  curl -sS -m 10 -o /dev/null "${auth[@]}" -d "$1" "$NTFY_TOPIC"
}

fail() {
  echo "$(date): ERROR $1" | tee -a "$LOG" >&2
  notify "❌ Paperless backup: $1"
  exit 1
}

# Never write to the system disk if the NAS disk is not mounted
mountpoint -q "$NAS" || fail "the NAS disk is not mounted"
[ -d "$BACKUPS" ] || fail "$BACKUPS does not exist"

exec 9>/run/lock/paperless_sync.lock
flock -n 9 || fail "the previous run is still going"

ssh_opts=(-o BatchMode=yes -o ConnectTimeout=15 -o ServerAliveInterval=30)

# The command itself is set in authorized_keys on copperfield
ssh -n -i "$EXPORT_KEY" "${ssh_opts[@]}" "$HOST" >> "$LOG" 2>&1 \
  || fail "the export failed, see $LOG"

# The documents are private, so only root can read the copy
mkdir -p "$DEST"
rsync -a --partial --delete --max-delete="$MAX_DELETE" \
  --chown=root:root --chmod=D700,F600 \
  --backup --backup-dir="$DELETED/$(date +%F)" \
  -e "ssh -i $COPY_KEY ${ssh_opts[*]}" "$HOST:./" "$DEST/" >> "$LOG" 2>&1
rc=$?
case $rc in
  0) ;;
  25) fail "more than $MAX_DELETE files were removed from the export, the rest were kept. Check that this is expected" ;;
  *) fail "rsync failed with code $rc, see $LOG" ;;
esac

# The import needs this file
[ -s "$DEST/manifest.json" ] || fail "the copy has no manifest.json, so it cannot be restored"

# Remove old folders of deleted files. The folder name is the date.
cutoff=$(date -d "-$KEEP_DAYS days" +%F)
for dir in "$DELETED"/20[0-9][0-9]-[0-9][0-9]-[0-9][0-9]; do
  [ -d "$dir" ] && [[ "$(basename "$dir")" < "$cutoff" ]] && rm -rf -- "$dir"
done

echo "$(date): OK" >> "$LOG"
notify "✅ Paperless exported and copied from copperfield to the NAS disk."
