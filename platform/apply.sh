#!/usr/bin/env bash
# Run ON THE HOST. Starts the ingress + CloudCLI, then publishes the apps
# (generates their Compose files from the workspace/*/.deploy.json manifests).
# Traefik discovers the routes by itself: no reload needed.
set -euo pipefail
cd "$(dirname "$0")"

echo ">> Platform (Traefik + CloudCLI)"
docker compose up -d --build

echo ">> Publishing the apps"
./publish.sh

echo "OK: routes active, certificates issued automatically by Traefik."
