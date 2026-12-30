#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
# AUTO-PUBLISH: run ON THE HOST (Docker access), NOT in the CloudCLI sandbox.
#
# How it works:
#   - The sandbox (where the AI writes code) only writes a small manifest,
#     workspace/<folder>/.deploy.json. It has NO Docker and NO control over the config.
#   - This script (privileged, on the host) reads the manifests and GENERATES each app's
#     Compose file from TRUSTED TEMPLATES, then starts/stops the containers.
#   - Traefik discovers the routes by itself (no reload).
#   - Reconciliation: an app without a manifest is unpublished automatically.
#
# Manifest (workspace/<folder>/.deploy.json):
#   { "name":"my-app", "subdomain":"my-app", "type":"dockerfile",
#     "dir":".", "port":8422, "public":true, "data":"/app/data" }
#   type = "static" (serves a folder with nginx) | "dockerfile" (builds the app's Dockerfile)
#   data = (optional) ABSOLUTE container path for PERSISTENT data. Mounted from
#          appdata/<name> (OUTSIDE the workspace -> the sandbox cannot overwrite it, and a
#          rebuild does not erase it). The project's data/ folder is copied there once, if
#          it already holds data. Put `data/` in a .dockerignore.
# ─────────────────────────────────────────────────────────────────────────────
set -euo pipefail
cd "$(dirname "$0")"

# App domain (<name>.$DOMAIN): PUBLISH_DOMAIN environment variable, else .env.
# Only the needed line is read: this script has no use for the Claude token.
DOMAIN="${PUBLISH_DOMAIN:-}"
if [ -z "$DOMAIN" ] && [ -f .env ]; then
  DOMAIN=$(sed -n 's/^PUBLISH_DOMAIN=//p' .env | tail -n1)
fi
[[ "$DOMAIN" =~ ^[a-z0-9]([a-z0-9.-]*[a-z0-9])?$ ]] \
  || { echo "PUBLISH_DOMAIN missing or invalid (see .env.example)"; exit 1; }
WS="workspace"
APPS="apps"
APPDATA="appdata"                                 # persistent stores, OUTSIDE the workspace
mkdir -p "$APPS" "$APPDATA"

command -v jq >/dev/null || { echo "jq is required (apt-get install -y jq)"; exit 1; }

declare -A wanted

# True if $1, with symbolic links resolved, is $2 or is below it.
inside() {
  local p; p=$(realpath -e -- "$1" 2>/dev/null) || return 1
  [ "$p" = "$2" ] || [[ "$p" == "$2"/* ]]
}
WS_REAL=$(realpath -e -- "$WS")

shopt -s nullglob
for manifest in "$WS"/*/.deploy.json; do
  appdir=$(dirname "$manifest"); folder=$(basename "$appdir")
  # The sandbox picks the folder name and can create symbolic links in it.
  [[ "$folder" =~ ^[A-Za-z0-9_]([A-Za-z0-9\ ._-]*[A-Za-z0-9._-])?$ ]] || { echo "SKIP $folder: invalid folder name"; continue; }
  app_real="$WS_REAL/$folder"
  inside "$manifest" "$app_real" || { echo "SKIP $folder: symbolic link leaves the app folder"; continue; }
  name=$(jq -r '.name // empty' "$manifest")
  sub=$(jq -r '.subdomain // .name // empty' "$manifest")
  type=$(jq -r '.type // "static"' "$manifest")
  dir=$(jq -r '.dir // "."' "$manifest")
  port=$(jq -r '.port // 80' "$manifest")
  public=$(jq -r 'if has("public") then .public else true end' "$manifest")
  dataPath=$(jq -r '.data // empty' "$manifest")

  # Strict validation (against injection: these values end up in labels/paths)
  [[ "$name" =~ ^[a-z0-9][a-z0-9-]{0,39}$ ]] || { echo "SKIP $manifest: invalid name"; continue; }
  [[ "$sub"  =~ ^[a-z0-9][a-z0-9-]{0,39}$ ]] || { echo "SKIP $manifest: invalid subdomain"; continue; }
  [[ "$port" =~ ^[0-9]{1,5}$ ]]              || { echo "SKIP $manifest: invalid port"; continue; }
  # Allowlists: `dir` and `data` are copied into the YAML, so no newline, space, quote
  # or ':' (which would add a mount option).
  [[ "$dir" =~ ^[A-Za-z0-9._-]+(/[A-Za-z0-9._-]+)*/?$ && "$dir" != *..* ]] \
    || { echo "SKIP $manifest: invalid dir"; continue; }
  inside "$appdir/$dir" "$app_real" || { echo "SKIP $manifest: dir is missing or outside the app folder"; continue; }
  if [ -n "$dataPath" ]; then
    [[ "$dataPath" =~ ^(/[A-Za-z0-9._-]+)+/?$ && "$dataPath" != *..* ]] \
      || { echo "SKIP $manifest: invalid data (expected a simple absolute path)"; continue; }
  fi
  wanted[$name]=1

  mw_line=""
  [ "$public" = "true" ] || mw_line="      - traefik.http.routers.$name.middlewares=lan-only"

  # Persistent data store (optional): appdata/<name> -> $dataPath (outside workspace)
  data_vol=""
  if [ -n "$dataPath" ]; then
    mkdir -p "$APPDATA/$name"
    # One-time import: if the store is empty but the project already has data, adopt it
    if [ -z "$(ls -A "$APPDATA/$name" 2>/dev/null)" ] \
       && inside "$WS/$folder/data" "$app_real" && [ -d "$WS/$folder/data" ] && [ -n "$(ls -A "$WS/$folder/data" 2>/dev/null)" ]; then
      cp -a "$WS/$folder/data/." "$APPDATA/$name/"
      echo "   (initial data adopted from $WS/$folder/data)"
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
    echo "SKIP $manifest: unknown type '$type'"; continue
  fi

  [ -n "$data_vol" ] && vols="${vols:+$vols
}$data_vol"
  vol_block=""; [ -n "$vols" ] && vol_block="    volumes:
$vols"

  cat > "$out/docker-compose.yml" <<YAML
# GENERATED by publish.sh, do not edit by hand (source: $WS/$folder/.deploy.json)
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

  # Build only when something changed: the generated Compose file or, for a "dockerfile"
  # app, the list of files in the build context with their size and date. Otherwise
  # `up -d --no-build`, which does nothing if the container runs and restarts it if not.
  # (Building every app every minute made dockerd grow until the kernel killed it.)
  fp=$( { cat "$out/docker-compose.yml"
          if [ "$type" = "dockerfile" ]; then
            ctx=$(realpath -e -- "$appdir/$dir")
            find "$ctx" \( -name node_modules -o -name .git -o -path "$ctx/data" \) -prune \
                 -o -type f -printf '%P %s %T@\n' 2>/dev/null | LC_ALL=C sort
          fi; } | sha256sum | cut -d' ' -f1 )
  stamp="$out/.built"
  if [ "$type" = "dockerfile" ] && { [ "$(cat "$stamp" 2>/dev/null)" != "$fp" ] \
       || ! docker image inspect "app-$name-$name" >/dev/null 2>&1; }; then
    echo ">> publish $name ($type, public=$public${dataPath:+, data=$dataPath}) [build]  -> https://$sub.$DOMAIN"
    if ( cd "$out" && timeout 600 docker compose up -d --build ); then
      echo "$fp" > "$stamp"
    else
      echo "!! $name: build failed or took over 10 min; retrying next run"
    fi
  else
    ( cd "$out" && docker compose up -d --no-build ) >/dev/null 2>&1 \
      || echo "!! $name: start failed"
  fi
done

# Reconciliation: unpublish apps without a manifest (but keep appdata/ = data)
for d in "$APPS"/*/; do
  n=$(basename "$d")
  if [ -z "${wanted[$n]:-}" ]; then
    echo "<< unpublish $n  (data kept in $APPDATA/$n)"
    ( cd "$d" && docker compose down 2>/dev/null || true )
    rm -rf "$d"
  fi
done

echo "OK."
