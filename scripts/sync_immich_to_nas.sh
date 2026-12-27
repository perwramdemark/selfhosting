#!/bin/bash
# Pulls Immich's photos and database dumps from copperfield to the NAS disk.
# From there, OMV's Rsnapshot and Rsync jobs carry them on to dumbledore.
# Run from root's crontab on houdini, after Immich's 02:00 dump and before
# Rsnapshot at 03:30. Use --dry-run to see what would change.

SOURCE="copperfield@192.168.1.11:./"   # the key only gives access to Immich's folder
SSH_KEY=/root/.ssh/immich_backup
NAS=/srv/dev-disk-by-uuid-0690e9fe-6a27-4996-832c-be833cab6446
DEST="$NAS/immich"
DELETED="$NAS/immich-deleted"          # deleted and replaced files, kept for KEEP_DAYS
KEEP_DAYS=30
MAX_DELETE=500
LOG=/home/houdini/scripts/immich_sync.log
NTFY_TOPIC="https://ntfy.w8k.site/scripts"

# Optional: NTFY_TOKEN. Not committed.
[ -f /home/houdini/scripts/.env ] && source /home/houdini/scripts/.env

DRY_RUN=0
[ "$1" = "--dry-run" ] && DRY_RUN=1

notify() {
  [ "$DRY_RUN" -eq 1 ] && return
  local auth=()
  [ -n "$NTFY_TOKEN" ] && auth=(-H "Authorization: Bearer $NTFY_TOKEN")
  curl -sS -m 10 -o /dev/null "${auth[@]}" -d "$1" "$NTFY_TOPIC"
}

fail() {
  echo "$(date): ERROR $1" | tee -a "$LOG" >&2
  notify "❌ Immich backup: $1"
  exit 1
}

# Never write to the system disk if the NAS disk is not mounted
mountpoint -q "$NAS" || fail "the NAS disk is not mounted"
[ -d "$DEST" ] || fail "$DEST does not exist"

exec 9>/run/lock/immich_sync.lock
flock -n 9 || fail "the previous run is still going"

# Immich can recreate thumbs and encoded-video. The one-off migration dump is
# only readable by root on copperfield.
opts=(-a --partial --delete --max-delete="$MAX_DELETE"
  --backup --backup-dir="$DELETED/$(date +%F)"
  --exclude=/thumbs/ --exclude=/encoded-video/ --exclude='/backups/migration-*'
  -e "ssh -i $SSH_KEY -o BatchMode=yes -o ConnectTimeout=15")

if [ "$DRY_RUN" -eq 1 ]; then
  rsync "${opts[@]}" --dry-run --stats --human-readable "$SOURCE" "$DEST/"
  exit
fi

rsync "${opts[@]}" "$SOURCE" "$DEST/" >> "$LOG" 2>&1
rc=$?
case $rc in
  0) ;;
  24) ;; # files disappeared during the copy; normal while Immich is in use
  25) fail "more than $MAX_DELETE files were deleted in Immich, the rest were kept. Check that this is expected" ;;
  *) fail "rsync failed with code $rc, see $LOG" ;;
esac

# A copy without a fresh database dump cannot be fully restored
if [ -z "$(find "$DEST/backups" -name 'immich-db-backup-*.sql.gz' -mtime -2 -print -quit)" ]; then
  fail "files were copied, but the newest database dump is more than 2 days old"
fi

# Remove old folders of deleted files. The folder name is the date.
cutoff=$(date -d "-$KEEP_DAYS days" +%F)
for dir in "$DELETED"/20[0-9][0-9]-[0-9][0-9]-[0-9][0-9]; do
  [ -d "$dir" ] && [[ "$(basename "$dir")" < "$cutoff" ]] && rm -rf -- "$dir"
done

echo "$(date): OK" >> "$LOG"
notify "✅ Immich copied from copperfield to the NAS disk."
