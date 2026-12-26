FROM alpine

RUN apk add --no-cache bash curl docker-cli

COPY watchdog.sh /watchdog.sh

HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
  CMD find /tmp/watchdog_heartbeat -mmin -1 | grep -q . || exit 1

ENTRYPOINT ["/watchdog.sh"]
