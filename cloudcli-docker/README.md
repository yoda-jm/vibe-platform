# CloudCLI (web UI for Claude Code) in Docker

The image used by `../platform`. The `docker-compose.yml` in this folder runs it on its own, on
a workstation, without Traefik.

To install the full platform, follow the
[tutorial](https://yoda-jm.github.io/vibe-platform/tutorial.html).

```bash
cp .env.example .env && chmod 600 .env
mkdir -p data claude-config        # create them first, or Docker creates them as root
docker compose up -d --build
docker compose exec cloudcli claude setup-token   # paste the token into .env
docker compose up -d
```

UI: http://localhost:3001. It asks you to create an account on first launch.
The mounted files must belong to uid 1000.

**Anyone who can reach the UI has a shell in the container and uses your Claude subscription.**
The Compose file publishes port 3001 on every interface: do not expose it to the Internet.
