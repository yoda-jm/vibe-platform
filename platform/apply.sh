#!/usr/bin/env bash
# À lancer SUR LA VM. Démarre l'ingress + CloudCLI, puis publie les apps
# (génère leurs compose depuis les manifestes workspace/*/.deploy.json).
# Traefik découvre les routes tout seul : aucun "reload" nécessaire.
set -euo pipefail
cd "$(dirname "$0")"

echo ">> Plateforme (Traefik + CloudCLI)"
docker compose up -d --build

echo ">> Publication des apps"
./publish.sh

echo "OK — routes actives, certificats émis automatiquement par Traefik."
