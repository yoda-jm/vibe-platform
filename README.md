# vibe-platform

A small self-hosted platform for building web apps with Claude Code from a browser, and
publishing them over HTTPS without touching the infrastructure.

**[Overview and diagrams](https://yoda-jm.github.io/vibe-platform/)** · **[Tutorial](https://yoda-jm.github.io/vibe-platform/tutorial.html)**

You code in [CloudCLI](https://www.npmjs.com/package/@cloudcli-ai/cloudcli). To publish, you add
a `.deploy.json` file to the app's folder: about a minute later, the app is at
`https://<name>.app.example.com`.

```
Internet ─(80/443)→ router ─→ Docker host
                                ├─ traefik    ingress, Let's Encrypt certificates
                                ├─ cloudcli   https://cloudcli.example.com:8443 (LAN)
                                └─ apps/*     https://<name>.app.example.com
```

## Contents

| Path | Role |
|---|---|
| `platform/docker-compose.yml` | Traefik and CloudCLI |
| `platform/publish.sh` | Reads the manifests, generates one Compose file per app, publishes and unpublishes |
| `platform/apply.sh` | Starts the stack, then publishes the apps |
| `platform/systemd/` | Start at boot, publish every minute, nightly build cache cleanup |
| `platform/host/setup.sh` | Docker host settings: live-restore, swap, units |
| `platform/workspace/` | Instructions for the Claude in the sandbox (templates to adapt) |
| `cloudcli-docker/` | CloudCLI image |
| `examples/` | A static app and an app that keeps data |
| `tests/` | Tests for `publish.sh`, without starting anything |
| `docs/` | Overview and tutorial (GitHub Pages) |

## Installation

The [tutorial](https://yoda-jm.github.io/vibe-platform/tutorial.html) covers each step. In short:

You need a Linux machine with Docker, Docker Compose and `jq`, and a domain.

1. **DNS**: point `*.app.example.com`, `cloudcli.example.com` and `traefik.example.com` to your
   public IP. On the LAN, point them to the machine (split DNS or `hosts`).
2. **Router**: forward ports 80 and 443 to the machine. **Never forward 8443.**
3. **Machine** (the systemd units expect `/opt/vibe`):
   ```bash
   git clone https://github.com/yoda-jm/vibe-platform /opt/vibe
   cd /opt/vibe/platform
   cp .env.example .env && chmod 600 .env    # then fill it in
   mkdir -p cloudcli/claude-config cloudcli/data
   chown -R 1000:1000 cloudcli workspace
   ./apply.sh
   host/setup.sh    # live-restore, swap if none, systemd units and timeouts, cache cleanup
   systemctl enable vibe-platform.service
   systemctl enable --now vibe-publish.timer
   ```
4. **Claude token**: run `docker compose exec cloudcli claude setup-token`, paste the token into
   `.env`, then run `docker compose up -d`.
5. Replace the example values in `platform/workspace/*.md`.

## Security

- CloudCLI gives a shell and access to a Claude subscription. It is only served on port 8443,
  and what protects it is that this port is not forwarded. The `lan-only` filter is an extra:
  behind a NAT, the source IP may be rewritten. This also applies to `public: false` apps,
  which are served on port 443 with only that filter.
- The sandbox has no access to Docker. It writes a manifest, which `publish.sh` validates before
  generating the configuration.
- `publish.sh` rejects symbolic links that leave the app's folder, but only at the time of the
  check: a link changed right afterwards is not detected.
- App Dockerfiles are built and run by the machine's Docker. Keep the platform for people you
  trust, on a dedicated machine.

## Tests and images

CI checks the scripts, tests `publish.sh` with valid and hostile manifests, and builds the
images, including once a week. Locally: `./tests/publish_test.sh`.

The CloudCLI image is not published: it contains Claude Code, which has a proprietary license.
Everyone builds it themselves, which also gets them the latest version: `BUILD=1 ./apply.sh`
rebuilds it (a plain `./apply.sh` keeps the current image, so a restart never waits on a build).

`publish.sh` runs every minute but builds an app only when its files changed (name, size, date;
`data/`, `node_modules` and `.git` are ignored) or its image is missing.

## License

MIT
