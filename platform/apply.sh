#!/usr/bin/env bash
# Run ON THE HOST. Starts the ingress + CloudCLI, then publishes the apps
# (generates their Compose files from the workspace/*/.deploy.json manifests).
# Traefik discovers the routes by itself: no reload needed.
set -euo pipefail
cd "$(dirname "$0")"

# Traefik first, with no build: the sites come back at once, even if the CloudCLI build
# is slow or hangs.
echo ">> Ingress (Traefik)"
docker compose up -d --no-build traefik

# CloudCLI is rebuilt only on request (BUILD=1 ./apply.sh) or when its image is missing.
echo ">> CloudCLI"
if [ "${BUILD:-0}" = "1" ] || ! docker image inspect cloudcli-local >/dev/null 2>&1; then
  timeout 1200 docker compose up -d --build cloudcli \
    || { echo "!! CloudCLI build failed or too long: using the existing image"; docker compose up -d --no-build cloudcli || true; }
else
  docker compose up -d --no-build cloudcli
fi

echo ">> Publishing the apps"
./publish.sh

echo "OK: routes active, certificates issued automatically by Traefik."
