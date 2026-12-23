# CloudCLI (UI web pour Claude Code) en Docker

Image utilisée par `../platform`. Le `docker-compose.yml` de ce dossier sert à la lancer
seule, sur un poste, sans Traefik.

Pour installer la plateforme complète, suis le
[tutoriel](https://yoda-jm.github.io/vibe-platform/tutoriel.html).

```bash
cp .env.example .env && chmod 600 .env
mkdir -p data claude-config        # à créer avant, sinon Docker les crée en root
docker compose up -d --build
docker compose exec cloudcli claude setup-token   # coller le jeton dans .env
docker compose up -d
```

UI : http://localhost:3001. Au premier lancement, elle fait créer un compte.
Les fichiers montés doivent appartenir à l'uid 1000.

**La personne qui accède à l'UI a un shell dans le conteneur et utilise ton abonnement
Claude.** Le compose publie le port 3001 sur toutes les interfaces : ne l'expose pas à Internet.
