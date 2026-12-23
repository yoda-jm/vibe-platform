# vibe-platform

Une petite plateforme auto-hébergée pour créer des applis web avec Claude Code depuis un
navigateur, et les publier en HTTPS sans toucher à l'infra.

**[Présentation et schémas](https://yoda-jm.github.io/vibe-platform/)** · **[Tutoriel](https://yoda-jm.github.io/vibe-platform/tutoriel.html)**

On code dans [CloudCLI](https://www.npmjs.com/package/@cloudcli-ai/cloudcli). Pour publier, on
écrit un fichier `.deploy.json` dans le dossier de l'appli : en une minute environ, elle est
sur `https://<nom>.app.example.com`.

```
Internet ─(80/443)→ routeur ─→ machine Docker
                                 ├─ traefik    ingress, certificats Let's Encrypt
                                 ├─ cloudcli   https://cloudcli.example.com:8443 (LAN)
                                 └─ apps/*     https://<nom>.app.example.com
```

## Contenu

| Chemin | Rôle |
|---|---|
| `platform/docker-compose.yml` | Traefik et CloudCLI |
| `platform/publish.sh` | Lit les manifestes, génère un compose par appli, publie et dépublie |
| `platform/apply.sh` | Démarre la stack, puis publie les applis |
| `platform/systemd/` | Démarrage au boot, publication chaque minute |
| `platform/workspace/` | Consignes données au Claude du bac à sable (modèles à adapter) |
| `cloudcli-docker/` | Image de CloudCLI |
| `examples/` | Une appli statique et une appli avec données |
| `tests/` | Tests de `publish.sh`, sans rien démarrer |
| `docs/` | Présentation et tutoriel (GitHub Pages) |

## Installation

Le [tutoriel](https://yoda-jm.github.io/vibe-platform/tutoriel.html) détaille chaque étape. En bref :

Il faut une machine Linux avec Docker, Docker Compose et `jq`, et un domaine.

1. **DNS** : fais pointer `*.app.example.com`, `cloudcli.example.com` et `traefik.example.com`
   vers ton IP publique. Sur le LAN, fais-les pointer vers la machine (split-DNS ou `hosts`).
2. **Routeur** : redirige les ports 80 et 443 vers la machine. **Ne redirige jamais 8443.**
3. **Machine** (les unités systemd attendent `/opt/vibe`) :
   ```bash
   git clone https://github.com/yoda-jm/vibe-platform /opt/vibe
   cd /opt/vibe/platform
   cp .env.example .env && chmod 600 .env    # puis remplis-le
   mkdir -p cloudcli/claude-config cloudcli/data
   chown -R 1000:1000 cloudcli workspace
   ./apply.sh
   cp systemd/* /etc/systemd/system/
   systemctl daemon-reload
   systemctl enable vibe-platform.service
   systemctl enable --now vibe-publish.timer
   ```
4. **Jeton Claude** : lance `docker compose exec cloudcli claude setup-token`, colle le jeton
   dans `.env`, puis `docker compose up -d`.
5. Remplace les valeurs d'exemple dans `platform/workspace/*.md`.

## Sécurité

- CloudCLI donne un shell et l'accès à un abonnement Claude. Il n'est servi que sur le port
  8443, et c'est l'absence de redirection de ce port qui le protège. Le filtre `lan-only` est
  un complément : derrière un NAT, l'IP source peut être réécrite. Cela vaut aussi pour les
  applis `public: false`, servies sur le port 443 avec ce seul filtre.
- Le bac à sable n'a pas accès à Docker. Il écrit un manifeste, que `publish.sh` valide avant
  de générer la configuration.
- `publish.sh` refuse les liens symboliques qui sortent du dossier de l'appli, mais au moment
  du contrôle seulement : un lien changé juste après n'est pas détecté.
- Les Dockerfiles des applis sont construits et exécutés par le Docker de la machine.
  Réserve la plateforme à des personnes de confiance, sur une machine dédiée.

## Tests et images

La CI vérifie les scripts, teste `publish.sh` avec des manifestes valides et hostiles, et
construit les images, y compris une fois par semaine. En local : `./tests/publish_test.sh`.

L'image CloudCLI n'est pas publiée : elle contient Claude Code, dont la licence est
propriétaire. Chacun la construit chez soi, ce qui donne aussi la dernière version.

## Licence

MIT
