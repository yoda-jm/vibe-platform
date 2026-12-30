#!/usr/bin/env bash
# Run ON THE HOST, as root, once (it is safe to run again). Hardens the Docker host:
#   - live-restore: containers (Traefik included) keep running if dockerd dies or restarts;
#     applied with a reload, so dockerd is not restarted;
#   - a swap file (SWAP_SIZE, default 3G) if the machine has no swap;
#   - systemd units: timeouts, nightly build cache cleanup.
# Each file it changes is copied to <file>.bak-<date> first.
set -euo pipefail
cd "$(dirname "$0")/.."
command -v jq >/dev/null || { echo "jq required"; exit 1; }
stamp=$(date +%Y%m%d)

# live-restore in /etc/docker/daemon.json (other keys kept)
f=/etc/docker/daemon.json
mkdir -p /etc/docker; [ -f "$f" ] || echo '{}' > "$f"
if [ "$(jq -r '."live-restore" // false' "$f")" != "true" ]; then
  cp -p "$f" "$f.bak-$stamp"
  jq '. + {"live-restore": true}' "$f.bak-$stamp" > "$f.new"
  dockerd --validate --config-file "$f.new"
  mv "$f.new" "$f"
  systemctl reload docker
fi
docker info --format 'live-restore: {{.LiveRestoreEnabled}}'

# Swap file, only if there is no swap at all
if [ -z "$(swapon --noheadings --show)" ]; then
  fallocate -l "${SWAP_SIZE:-3G}" /swapfile
  chmod 600 /swapfile && mkswap /swapfile >/dev/null && swapon /swapfile
  grep -q '^/swapfile ' /etc/fstab || { cp -p /etc/fstab "/etc/fstab.bak-$stamp"; echo '/swapfile none swap sw 0 0' >> /etc/fstab; }
fi
swapon --show

# systemd units and drop-ins
cp systemd/*.service systemd/*.timer /etc/systemd/system/
for d in systemd/*.service.d; do
  mkdir -p "/etc/systemd/system/$(basename "$d")"
  cp "$d"/*.conf "/etc/systemd/system/$(basename "$d")/"
done
systemctl daemon-reload
systemctl enable --now docker-builder-prune.timer
echo "OK"
