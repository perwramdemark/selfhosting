#!/bin/bash
# Lists which users each running container's processes run as.
# Uses "docker top" so it also works for images without a ps binary.

RED='\033[0;31m'
YELLOW='\033[0;33m'
GREEN='\033[0;32m'
NC='\033[0m'

for container in $(docker ps -q); do
    name=$(docker inspect --format '{{.Name}}' "$container" | sed 's/^\///')

    if ! top=$(docker top "$container" -eo uid,pid,comm 2>/dev/null); then
        echo -e "${YELLOW}[?] UNKNOWN:${NC} ${name} could not be inspected"
        continue
    fi

    root=$(echo "$top" | awk 'NR>1 && $1==0 {print $3}' | sort -u | paste -sd, -)
    other=$(echo "$top" | awk 'NR>1 && $1!=0 {print $1}' | sort -u | paste -sd, -)

    if [ -z "$root" ]; then
        echo -e "${GREEN}[✓] SAFE:${NC} ${name} runs as uid ${other}"
    elif [ -z "$other" ]; then
        echo -e "${RED}[!] ROOT:${NC} ${name} runs only as root (${root})"
    else
        # Normal for LinuxServer.io images: s6 is root, the app should not be
        echo -e "${YELLOW}[~] MIXED:${NC} ${name} root: ${root}; other uids: ${other}"
    fi
done
