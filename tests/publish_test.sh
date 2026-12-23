#!/usr/bin/env bash
# Teste publish.sh sans rien démarrer : `docker` est remplacé par un faux.
# Il faut jq, et Docker Compose pour valider les fichiers générés.
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/bin" "$T/p/workspace" "$T/dehors"
printf '#!/bin/sh\nexit 0\n' > "$T/bin/docker"; chmod +x "$T/bin/docker"
cp "$ROOT/platform/publish.sh" "$T/p/"
cp "$ROOT/platform/.env.example" "$T/p/.env"
cp -R "$ROOT/examples/." "$T/p/workspace/"
W="$T/p/workspace"
echo secret > "$T/dehors/secret"

manifeste() { mkdir -p "$W/$1"; jq -n "$2" > "$W/$1/.deploy.json"; }
publier() { (cd "$T/p" && PATH="$T/bin:$PATH" ./publish.sh) > "$T/log" 2>&1 || { cat "$T/log"; exit 1; }; }
echecs=0
ok() { if "${@:2}"; then echo "ok    $1"; else echo "ÉCHEC $1"; echecs=$((echecs+1)); fi; }
publiee() { [ -f "$T/p/apps/$1/docker-compose.yml" ]; }
refusee() { ! publiee "$1"; }

# Acceptés
manifeste "avec espace" '{name:"avec-espace", dir:"site/", public:false}'; mkdir "$W/avec espace/site"
mkdir "$W/compteur/data"; echo 41 > "$W/compteur/data/visites.txt"
# Refusés
manifeste dir-injection  '{name:"dir-injection", dir:".:/x\n      - /:/host"}'
manifeste data-injection '{name:"data-injection", data:"/d\n      - /:/host"}'
manifeste data-option    '{name:"data-option", data:"/d:rw"}'
manifeste data-relatif   '{name:"data-relatif", data:"d"}'
manifeste dir-parent     '{name:"dir-parent", dir:"../compteur"}'
manifeste dir-absent     '{name:"dir-absent", dir:"nulle-part"}'
manifeste nom-invalide   '{name:"Nom Invalide"}'
manifeste sous-domaine   '{name:"sous-domaine", subdomain:"a`) || Host(`b"}'
manifeste port-invalide  '{name:"port-invalide", type:"dockerfile", port:"80\"x"}'
manifeste type-inconnu   '{name:"type-inconnu", type:"compose"}'
manifeste 'deux: points' '{name:"deux-points"}'
manifeste dir-lien       '{name:"dir-lien", dir:"lien"}'; ln -s "$T/dehors" "$W/dir-lien/lien"
manifeste data-lien      '{name:"data-lien", data:"/d"}'; ln -s "$T/dehors" "$W/data-lien/data"

publier
for a in bonjour compteur avec-espace; do
  ok "$a publiée" publiee "$a"
  ok "$a : compose valide" docker compose -f "$T/p/apps/$a/docker-compose.yml" config -q
done
ok "app privée filtrée"        grep -q 'middlewares=lan-only' "$T/p/apps/avec-espace/docker-compose.yml"
ok "app publique non filtrée"  bash -c '! grep -q lan-only "$1"' _ "$T/p/apps/bonjour/docker-compose.yml"
ok "données initiales reprises" grep -qx 41 "$T/p/appdata/compteur/visites.txt"
for a in dir-injection data-injection data-option data-relatif dir-parent dir-absent \
         sous-domaine port-invalide type-inconnu deux-points dir-lien; do
  ok "$a refusée" refusee "$a"
done
ok "nom invalide refusé" bash -c '[ ! -e "$1/Nom Invalide" ]' _ "$T/p/apps"
ok "lien data/ non suivi" bash -c '[ ! -e "$1" ]' _ "$T/p/appdata/data-lien/secret"

echo 42 > "$T/p/appdata/compteur/visites.txt"
publier
ok "données non écrasées" grep -qx 42 "$T/p/appdata/compteur/visites.txt"
rm "$W/compteur/.deploy.json"
publier
ok "app retirée"        refusee compteur
ok "données conservées" test -f "$T/p/appdata/compteur/visites.txt"

sed -i '/^PUBLISH_DOMAIN=/d' "$T/p/.env"
ok "refus sans domaine" bash -c '! (cd "$1" && PATH="$2:$PATH" ./publish.sh >/dev/null 2>&1)' _ "$T/p" "$T/bin"

[ "$echecs" -eq 0 ] || { echo "$echecs échec(s)"; cat "$T/log"; exit 1; }
echo "Tout passe."
