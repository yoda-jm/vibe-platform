#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
# AUTO-PUBLISH — à lancer SUR LA VM (accès Docker), PAS dans le sandbox CloudCLI.
#
# Principe (sûr par conception) :
#   - Le sandbox (où l'IA écrit du code) ne fait qu'écrire un petit manifeste
#     workspace/<dossier>/.deploy.json — il n'a NI docker, NI la main sur la conf.
#   - Ce script (privilégié, hôte) lit ces manifestes et GÉNÈRE le docker-compose
#     de chaque app à partir de TEMPLATES DE CONFIANCE, puis démarre/arrête les conteneurs.
#   - Traefik découvre les routes tout seul (aucun reload).
#   - Réconciliation : une app sans manifeste est dépubliée automatiquement.
#
# Manifeste (workspace/<dossier>/.deploy.json) :
#   { "name":"mon-app", "subdomain":"mon-app", "type":"dockerfile",
#     "dir":".", "port":8422, "public":true, "data":"/app/data" }
#   type = "static" (sert un dossier via nginx) | "dockerfile" (build le Dockerfile de l'app)
#   data = (optionnel) chemin ABSOLU conteneur pour des données PERSISTANTES. Monté depuis
#          appdata/<name> (HORS du dossier de travail -> le sandbox ne peut jamais l'écraser,
#          et un rebuild ne l'efface pas). Reprise automatique une seule fois du dossier
#          data/ du projet s'il contient déjà des données. Mets `data/` dans un .dockerignore.
# ─────────────────────────────────────────────────────────────────────────────
set -euo pipefail
cd "$(dirname "$0")"

# Domaine des apps (<nom>.$DOMAIN) : variable d'env PUBLISH_DOMAIN, sinon .env.
# On lit la seule ligne utile : inutile d'exposer le jeton Claude à ce script.
DOMAIN="${PUBLISH_DOMAIN:-}"
if [ -z "$DOMAIN" ] && [ -f .env ]; then
  DOMAIN=$(sed -n 's/^PUBLISH_DOMAIN=//p' .env | tail -n1)
fi
[[ "$DOMAIN" =~ ^[a-z0-9]([a-z0-9.-]*[a-z0-9])?$ ]] \
  || { echo "PUBLISH_DOMAIN absent ou invalide (voir .env.example)"; exit 1; }
WS="workspace"
APPS="apps"
APPDATA="appdata"                                 # stores persistants, HORS du workspace
mkdir -p "$APPS" "$APPDATA"

command -v jq >/dev/null || { echo "jq requis (apt-get install -y jq)"; exit 1; }

declare -A wanted

# Vrai si $1, liens symboliques résolus, est $2 ou se trouve dessous.
inside() {
  local p; p=$(realpath -e -- "$1" 2>/dev/null) || return 1
  [ "$p" = "$2" ] || [[ "$p" == "$2"/* ]]
}
WS_REAL=$(realpath -e -- "$WS")

shopt -s nullglob
for manifest in "$WS"/*/.deploy.json; do
  appdir=$(dirname "$manifest"); folder=$(basename "$appdir")
  # Le sandbox choisit le nom du dossier et peut y créer des liens symboliques.
  [[ "$folder" =~ ^[A-Za-z0-9_]([A-Za-z0-9\ ._-]*[A-Za-z0-9._-])?$ ]] || { echo "SKIP $folder : nom de dossier invalide"; continue; }
  app_real="$WS_REAL/$folder"
  inside "$manifest" "$app_real" || { echo "SKIP $folder : lien symbolique hors du dossier de l'app"; continue; }
  name=$(jq -r '.name // empty' "$manifest")
  sub=$(jq -r '.subdomain // .name // empty' "$manifest")
  type=$(jq -r '.type // "static"' "$manifest")
  dir=$(jq -r '.dir // "."' "$manifest")
  port=$(jq -r '.port // 80' "$manifest")
  public=$(jq -r 'if has("public") then .public else true end' "$manifest")
  dataPath=$(jq -r '.data // empty' "$manifest")

  # Validation stricte (anti-injection : ces valeurs finissent dans des labels/paths)
  [[ "$name" =~ ^[a-z0-9][a-z0-9-]{0,39}$ ]] || { echo "SKIP $manifest : name invalide"; continue; }
  [[ "$sub"  =~ ^[a-z0-9][a-z0-9-]{0,39}$ ]] || { echo "SKIP $manifest : subdomain invalide"; continue; }
  [[ "$port" =~ ^[0-9]{1,5}$ ]]              || { echo "SKIP $manifest : port invalide"; continue; }
  # Listes blanches : `dir` et `data` sont recopiés dans le YAML, donc ni retour à la
  # ligne, ni espace, ni guillemet, ni ':' (qui ajouterait une option de montage).
  [[ "$dir" =~ ^[A-Za-z0-9._-]+(/[A-Za-z0-9._-]+)*/?$ && "$dir" != *..* ]] \
    || { echo "SKIP $manifest : dir invalide"; continue; }
  inside "$appdir/$dir" "$app_real" || { echo "SKIP $manifest : dir absent ou hors du dossier de l'app"; continue; }
  if [ -n "$dataPath" ]; then
    [[ "$dataPath" =~ ^(/[A-Za-z0-9._-]+)+/?$ && "$dataPath" != *..* ]] \
      || { echo "SKIP $manifest : data invalide (chemin absolu simple attendu)"; continue; }
  fi
  wanted[$name]=1

  mw_line=""
  [ "$public" = "true" ] || mw_line="      - traefik.http.routers.$name.middlewares=lan-only"

  # Store de données persistantes (optionnel) : appdata/<name> -> $dataPath (hors workspace)
  data_vol=""
  if [ -n "$dataPath" ]; then
    mkdir -p "$APPDATA/$name"
    # Reprise unique : si le store est vide mais que le projet a déjà des données, on les adopte
    if [ -z "$(ls -A "$APPDATA/$name" 2>/dev/null)" ] \
       && inside "$WS/$folder/data" "$app_real" && [ -d "$WS/$folder/data" ] && [ -n "$(ls -A "$WS/$folder/data" 2>/dev/null)" ]; then
      cp -a "$WS/$folder/data/." "$APPDATA/$name/"
      echo "   (données initiales adoptées depuis $WS/$folder/data)"
    fi
    chmod -R 0777 "$APPDATA/$name" 2>/dev/null || true
    data_vol="      - ../../$APPDATA/$name:$dataPath"
  fi

  out="$APPS/$name"; mkdir -p "$out"
  if [ "$type" = "static" ]; then
    svc_img="    image: nginx:alpine"
    env_block=""
    vols="      - ../../$WS/$folder/$dir:/usr/share/nginx/html:ro"
    svc_port=80
  elif [ "$type" = "dockerfile" ]; then
    svc_img="    build: ../../$WS/$folder/$dir"
    env_block="    environment:
      PORT: \"$port\""
    vols=""
    svc_port=$port
  else
    echo "SKIP $manifest : type inconnu '$type'"; continue
  fi

  [ -n "$data_vol" ] && vols="${vols:+$vols
}$data_vol"
  vol_block=""; [ -n "$vols" ] && vol_block="    volumes:
$vols"

  cat > "$out/docker-compose.yml" <<YAML
# GÉNÉRÉ par publish.sh — ne pas éditer à la main (source: $WS/$folder/.deploy.json)
name: app-$name
networks: { edge: { external: true } }
services:
  $name:
$svc_img
    restart: unless-stopped
${env_block}
${vol_block}
    mem_limit: 512m
    cpus: 1.0
    networks: [edge]
    labels:
      - traefik.enable=true
      - traefik.http.routers.$name.rule=Host(\`$sub.$DOMAIN\`)
      - traefik.http.routers.$name.entrypoints=websecure
      - traefik.http.routers.$name.tls.certresolver=le
      - traefik.http.services.$name.loadbalancer.server.port=$svc_port
$mw_line
YAML

  echo ">> publish $name ($type, public=$public${dataPath:+, data=$dataPath})  -> https://$sub.$DOMAIN"
  ( cd "$out" && docker compose up -d --build )
done

# Réconciliation : dépublier ce qui n'a plus de manifeste (mais garder appdata/ = données)
for d in "$APPS"/*/; do
  n=$(basename "$d")
  if [ -z "${wanted[$n]:-}" ]; then
    echo "<< unpublish $n  (données conservées dans $APPDATA/$n)"
    ( cd "$d" && docker compose down 2>/dev/null || true )
    rm -rf "$d"
  fi
done

echo "OK."
