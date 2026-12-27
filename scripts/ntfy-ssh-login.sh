#!/bin/bash
# Run by PAM. In /etc/pam.d/sshd:
#   session optional pam_exec.so /home/houdini/scripts/ntfy-ssh-login.sh
[ "${PAM_TYPE}" = "open_session" ] || exit 0

# Optional: NTFY_TOKEN. Not committed.
[ -f /home/houdini/scripts/.env ] && source /home/houdini/scripts/.env

auth=()
[ -n "$NTFY_TOKEN" ] && auth=(-H "Authorization: Bearer $NTFY_TOKEN")

curl -sS -m 5 -o /dev/null \
  "${auth[@]}" \
  -H prio:high \
  -H tags:warning \
  -d "SSH login: ${PAM_USER} on houdini from ${PAM_RHOST}" \
  https://ntfy.w8k.site/ssh-logins
exit 0
