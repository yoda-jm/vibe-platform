#!/usr/bin/env bash
# Tests publish.sh without starting anything: `docker` is replaced with a stub.
# Needs jq, and Docker Compose to validate the generated files.
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/bin" "$T/p/workspace" "$T/outside"
printf '#!/bin/sh\nexit 0\n' > "$T/bin/docker"; chmod +x "$T/bin/docker"
cp "$ROOT/platform/publish.sh" "$T/p/"
cp "$ROOT/platform/.env.example" "$T/p/.env"
cp -R "$ROOT/examples/." "$T/p/workspace/"
W="$T/p/workspace"
echo secret > "$T/outside/secret"

manifest() { mkdir -p "$W/$1"; jq -n "$2" > "$W/$1/.deploy.json"; }
publish() { (cd "$T/p" && PATH="$T/bin:$PATH" ./publish.sh) > "$T/log" 2>&1 || { cat "$T/log"; exit 1; }; }
failures=0
ok() { if "${@:2}"; then echo "ok    $1"; else echo "FAIL  $1"; failures=$((failures+1)); fi; }
published() { [ -f "$T/p/apps/$1/docker-compose.yml" ]; }
rejected() { ! published "$1"; }

# Accepted
manifest "with space" '{name:"with-space", dir:"site/", public:false}'; mkdir "$W/with space/site"
mkdir "$W/counter/data"; echo 41 > "$W/counter/data/visits.txt"
# Rejected
manifest dir-injection  '{name:"dir-injection", dir:".:/x\n      - /:/host"}'
manifest data-injection '{name:"data-injection", data:"/d\n      - /:/host"}'
manifest data-option    '{name:"data-option", data:"/d:rw"}'
manifest data-relative   '{name:"data-relative", data:"d"}'
manifest dir-parent     '{name:"dir-parent", dir:"../counter"}'
manifest dir-missing     '{name:"dir-missing", dir:"nowhere"}'
manifest invalid-name   '{name:"Invalid Name"}'
manifest bad-subdomain   '{name:"bad-subdomain", subdomain:"a`) || Host(`b"}'
manifest invalid-port  '{name:"invalid-port", type:"dockerfile", port:"80\"x"}'
manifest unknown-type   '{name:"unknown-type", type:"compose"}'
manifest 'two: points' '{name:"colon-folder"}'
manifest dir-link       '{name:"dir-link", dir:"link"}'; ln -s "$T/outside" "$W/dir-link/link"
manifest data-link      '{name:"data-link", data:"/d"}'; ln -s "$T/outside" "$W/data-link/data"

publish
for a in hello counter with-space; do
  ok "$a published" published "$a"
  ok "$a: valid Compose file" docker compose -f "$T/p/apps/$a/docker-compose.yml" config -q
done
ok "private app filtered"        grep -q 'middlewares=lan-only' "$T/p/apps/with-space/docker-compose.yml"
ok "public app not filtered"  bash -c '! grep -q lan-only "$1"' _ "$T/p/apps/hello/docker-compose.yml"
ok "initial data imported" grep -qx 41 "$T/p/appdata/counter/visits.txt"
for a in dir-injection data-injection data-option data-relative dir-parent dir-missing \
         bad-subdomain invalid-port unknown-type colon-folder dir-link; do
  ok "$a rejected" rejected "$a"
done
ok "invalid name rejected" bash -c '[ ! -e "$1/Invalid Name" ]' _ "$T/p/apps"
ok "data/ link not followed" bash -c '[ ! -e "$1" ]' _ "$T/p/appdata/data-link/secret"

echo 42 > "$T/p/appdata/counter/visits.txt"
publish
ok "data not overwritten" grep -qx 42 "$T/p/appdata/counter/visits.txt"
rm "$W/counter/.deploy.json"
publish
ok "app removed"        rejected counter
ok "data kept" test -f "$T/p/appdata/counter/visits.txt"

# Builds only when the app changed (docker stub that logs calls and remembers built images)
cat > "$T/bin/docker" <<STUB
#!/bin/sh
echo "\$*" >> "$T/calls"
case "\$*" in
  "image inspect "*) [ -f "$T/img-\$3" ]; exit ;;
  *"--no-build"*) ;;
  *"--build"*) touch "$T/img-app-counter-counter" ;;
esac
exit 0
STUB
builds() { : > "$T/calls"; publish; grep -c -- 'up -d --build' "$T/calls" || true; }
cp "$ROOT/examples/counter/.deploy.json" "$W/counter/"
ok "first run builds"          test "$(builds)" -eq 1
ok "unchanged: no build"       test "$(builds)" -eq 0
echo 43 > "$W/counter/data/visits.txt"
ok "data/ change: no build"    test "$(builds)" -eq 0
touch -d '2000-01-01' "$W/counter/Dockerfile"
ok "code change: build"        test "$(builds)" -eq 1
rm "$T/img-app-counter-counter"
ok "missing image: build"      test "$(builds)" -eq 1

sed -i '/^PUBLISH_DOMAIN=/d' "$T/p/.env"
ok "refuses to run without a domain" bash -c '! (cd "$1" && PATH="$2:$PATH" ./publish.sh >/dev/null 2>&1)' _ "$T/p" "$T/bin"

[ "$failures" -eq 0 ] || { echo "$failures failure(s)"; cat "$T/log"; exit 1; }
echo "All tests pass."
