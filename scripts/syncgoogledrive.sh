#!/bin/bash

# Provides KUMA_PUSH_GOOGLEDRIVE (Uptime Kuma push token). Not committed.
source /home/houdini/scripts/.env

NAS=/srv/dev-disk-by-uuid-0690e9fe-6a27-4996-832c-be833cab6446
PUSH_URL="http://houdini:3001/api/push/${KUMA_PUSH_GOOGLEDRIVE:?not set in scripts/.env}"

# Files deleted or overwritten by the sync are moved to --backup-dir.
# The sync aborts if it would delete more than --max-delete files.
if /usr/bin/rclone sync mygoogledrive:/ "$NAS/GoogleDrive" \
  --backup-dir "$NAS/rclone-deleted/GoogleDrive/$(date +%F)" \
  --max-delete 500 \
  --log-file=/home/houdini/scripts/rclone.log --log-level NOTICE; then
  curl -sS -m 10 -o /dev/null "$PUSH_URL?status=up&msg=OK&ping="
else
  curl -sS -m 10 -o /dev/null "$PUSH_URL?status=down&msg=Sync%20NOK&ping="
  exit 1
fi
