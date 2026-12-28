#!/bin/sh
# Exports APT unattended-upgrades health and reboot-required status for
# node_exporter's textfile collector. Uses read-only apt-get simulation
# (no locks, no network).
set -eu

TEXTFILE_DIR="${1:-/var/lib/node_exporter/textfile_collector}"
OUT_FILE="${TEXTFILE_DIR}/apt_health.prom"
TMP_FILE="${OUT_FILE}.$$"

[ -d "$TEXTFILE_DIR" ] || exit 0

upgrades_pending=$(
  LC_ALL=C apt-get -s -o Debug::NoLocking=true dist-upgrade 2>/dev/null \
    | grep -c '^Inst ' || true
)

running_kernel=$(uname -r)
latest_kernel=$(ls -1 /boot/vmlinuz-* 2>/dev/null | sed 's|/boot/vmlinuz-||' | sort -V | tail -n 1 || true)
reboot_required=0
if [ -f /var/run/reboot-required ] || { [ -n "$latest_kernel" ] && [ "$running_kernel" != "$latest_kernel" ]; }; then
  reboot_required=1
fi

last_update=0
for stamp in /var/lib/apt/periodic/update-stamp /var/lib/apt/periodic/update-success-stamp; do
  if [ -e "$stamp" ]; then
    ts=$(stat -c %Y "$stamp" 2>/dev/null || echo 0)
    [ "$ts" -gt "$last_update" ] && last_update="$ts"
  fi
done
if [ "$last_update" -eq 0 ] && [ -e /var/cache/apt/pkgcache.bin ]; then
  last_update=$(stat -c %Y /var/cache/apt/pkgcache.bin 2>/dev/null || echo 0)
fi

cat <<EOF > "$TMP_FILE"
# HELP apt_upgrades_pending Number of APT packages with pending upgrades.
# TYPE apt_upgrades_pending gauge
apt_upgrades_pending ${upgrades_pending}
# HELP node_reboot_required Whether the node requires a reboot (flag file or newer kernel installed).
# TYPE node_reboot_required gauge
node_reboot_required ${reboot_required}
# HELP apt_last_update_timestamp_seconds Unix timestamp of the last periodic APT index update.
# TYPE apt_last_update_timestamp_seconds gauge
apt_last_update_timestamp_seconds ${last_update}
EOF

chmod 0644 "$TMP_FILE"
mv "$TMP_FILE" "$OUT_FILE"
