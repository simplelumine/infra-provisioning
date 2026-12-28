#!/bin/sh
# Pings the heartbeat when the newest off-site (S3) etcd snapshot is fresh,
# and reports a failure otherwise. Configured via /etc/default/etcd-backup-check.
set -u
. /etc/default/etcd-backup-check

newest=$(k3s etcd-snapshot ls 2>/dev/null | awk '$2 ~ /^s3:\/\// {print $4}' | sort | tail -n 1)

if [ -n "$newest" ] && [ $(( $(date +%s) - $(date -d "$newest" +%s) )) -le "$MAX_AGE_SECONDS" ]; then
  curl -fsS -m 10 --retry 3 -o /dev/null "$HC_URL"
else
  curl -fsS -m 10 --retry 3 -o /dev/null --data-raw "newest s3 snapshot: ${newest:-none}" "$HC_URL/fail"
fi
