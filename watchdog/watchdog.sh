#!/bin/bash

TARGET_CONTAINER="$1"
CHECK_INTERVAL=10  # sekunder
# ntfy topic
NTFY_TOPIC="https://ntfy.w8k.site/scripts"
HEARTBEAT_FILE="/tmp/watchdog_heartbeat"

if [ -z "$TARGET_CONTAINER" ]; then
    echo "Usage: watchdog <container-name>"
    exit 1
fi

echo "Starting watchdog for container: $TARGET_CONTAINER"

FAILED=0

notify() {
    local auth=()
    [ -n "$NTFY_TOKEN" ] && auth=(-H "Authorization: Bearer $NTFY_TOKEN")
    curl -sS -m 10 -o /dev/null "${auth[@]}" -d "$1" "$NTFY_TOPIC"
}

while true; do
    touch "$HEARTBEAT_FILE"
    # Kontrollera om containern körs
    if ! docker ps --format '{{.Names}}' | grep -q "^${TARGET_CONTAINER}$"; then
        echo "$(date): $TARGET_CONTAINER är inte igång. Startar om..."
        if docker start "$TARGET_CONTAINER"; then
            notify "✅ ${TARGET_CONTAINER} was successfully restarted."
            FAILED=0
        elif [ "$FAILED" -eq 0 ]; then
            # Notify once per outage, not every CHECK_INTERVAL
            notify "❌ ${TARGET_CONTAINER} is down and could not be started."
            FAILED=1
        fi
    fi
    sleep $CHECK_INTERVAL
done
