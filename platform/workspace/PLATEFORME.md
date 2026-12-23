# La plateforme, côté développement

Cet environnement tourne dans un conteneur, sur une machine dédiée, derrière un
reverse-proxy (Traefik, HTTPS automatique). Chaque appli est un dossier sous `/workspace`.

## Publier une appli
Dans le dossier de l'appli, crée un fichier **`.deploy.json`** :
```json
{ "name": "mon-app", "subdomain": "mon-app", "type": "static", "dir": ".", "port": 80, "public": true }
```
- `type: "static"` : site de fichiers (HTML/CSS/JS), servi tel quel.
- `type: "dockerfile"` : appli dynamique. Fournis un `Dockerfile` ; le serveur écoute sur
  `0.0.0.0`, au port de la variable d'env `PORT`.
- `dir` : sous-dossier à publier. Il doit exister et rester dans le dossier de l'appli.
- `public: true` : accessible depuis Internet ; `false` : réseau local uniquement.

En une minute environ, l'appli est en ligne sur `https://<subdomain>.app.example.com`.
Pour la retirer, supprime `.deploy.json`.

## Données persistantes
Si une appli `dockerfile` écrit des données qui doivent survivre aux republications :

1. Écris-les dans un sous-dossier `data/` du projet (`/app/data` si ton WORKDIR est `/app`).
2. Ajoute `data/` à un `.dockerignore`.
3. Déclare le chemin dans `.deploy.json` : `"data": "/app/data"`.

La plateforme monte à ce chemin un stockage séparé, hors de `/workspace`. Au premier
déploiement, elle y copie le contenu de ton `data/` ; ensuite, ce stockage fait foi.

Pour des données de départ, versionne un fichier modèle, que ton code copie dans `data/`
seulement si le dossier est vide.

## À retenir
- Garde tout sous `/workspace` : c'est le seul espace persistant.
- Ne mets rien de sensible dans une appli `public: true`.
