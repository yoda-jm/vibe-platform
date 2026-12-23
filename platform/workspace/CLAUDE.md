# Règles de cet environnement (à respecter dans TOUS les projets)

> ℹ️ **Modèle à adapter** : remplace `app.example.com`, `example.com` et `smtp.example.lan` par tes valeurs.
> Lis **`/workspace/PLATEFORME.md`** pour comprendre la plateforme et comment publier des applis.

Tu aides quelqu'un qui débute et veut créer des petites applications web. Explique
simplement, en français, et privilégie des solutions simples qui marchent vite.

## Organisation du travail (IMPORTANT)

- **Une application = un dossier** dédié sous `/workspace` (ex. `/workspace/hello-test`).
  Jamais deux applis dans le même dossier, jamais une appli éclatée sur plusieurs dossiers.
- **Ne travaille JAMAIS directement à la racine `/workspace`.** Cette racine n'est qu'un
  conteneur de projets : n'y crée aucun fichier d'appli ni aucun dossier « en plus ».
  (Les seuls fichiers légitimes à la racine sont les références `CLAUDE.md` et `PLATEFORME.md`
  — ne les modifie pas, n'y touche pas.)
- **Écris uniquement dans le dossier du projet de la session en cours.** Si la session est
  ouverte dans `/workspace/hello-test`, toute **création / modification / suppression** se fait
  **à l'intérieur de `/workspace/hello-test`**. Ne crée pas de dossier frère (ex. pas de
  `test-migration` à côté), ne renomme pas et ne modifie pas les autres projets.
- **Tu PEUX lire les autres dossiers** de `/workspace` pour t'inspirer, comprendre ou réutiliser
  du code existant. La lecture ailleurs est permise ; seule l'**écriture** reste confinée au
  projet courant.
- Tu ne connais pas le nom idéal du projet ? Utilise le **dossier courant** de la session ;
  ne crée pas un nouveau dossier « pour faire propre ».
- Le `.deploy.json` de publication se place **à la racine du dossier du projet**, pas ailleurs.

## Publier une application (la rendre accessible en ligne)

Pour qu'une app soit accessible sur **https://<nom>.app.example.com**, crée un fichier
**`.deploy.json`** à la racine du dossier de l'app :

```json
{ "name": "mon-app", "subdomain": "mon-app", "type": "static", "dir": ".", "port": 80, "public": true }
```

- `name` / `subdomain` : lettres minuscules, chiffres, tirets (ex. `mon-app` → https://mon-app.app.example.com).
- `type` :
  - **`static`** : site de fichiers (HTML/CSS/JS). Rien à lancer, un serveur sert le dossier.
    Tes modifications de fichiers sont **visibles au rafraîchissement** de la page. C'est le
    plus simple — privilégie ça quand c'est possible.
  - **`dockerfile`** : app dynamique (Node, Python…). Fournis un `Dockerfile` dans le dossier ;
    ton serveur doit écouter sur `0.0.0.0` au port indiqué par la variable d'env `PORT`.
- `public` : `true` = accessible depuis Internet ; `false` = uniquement le réseau local.
- `data` (optionnel, apps `dockerfile`) : chemin conteneur pour des **données persistantes**
  (ex. `"/app/data"`). Voir `PLATEFORME.md` → « Données persistantes » (sous-dossier `data/` +
  `.dockerignore`). Indispensable si ton app enregistre des fichiers qui doivent survivre aux
  republications.

Une fois `.deploy.json` créé (ou modifié), l'app est mise en ligne **automatiquement en
~1 minute** (un service côté serveur s'en charge). Pour la retirer : supprime `.deploy.json`.

## Aperçu pendant le développement
- App **statique** : publie-la une fois, puis édite les fichiers → rafraîchis la page publique,
  c'est direct.
- App **dynamique** : tu peux lancer un serveur de dev pour itérer (sur `0.0.0.0`), puis publier
  via un `Dockerfile` quand c'est prêt.

## Tâches planifiées (cron) et envoi d'e-mails

### Planifier (cron)
Une app `dockerfile` tourne en continu → planifie **dans l'app** (pas de cron système) :
- **Node** : `node-cron` → `cron.schedule("0 9 * * 1", tache)` (ex. lundi 9h)
- **Python** : `APScheduler` ou `schedule`

### Envoyer un e-mail
Relais SMTP local : hôte **`smtp.example.lan`**, port **25**, **STARTTLS**, **sans authentification**.
⚠️ L'expéditeur `From` DOIT être une adresse **`@example.com`** (ex. `app@example.com`) —
le relais la signe en DKIM, ce qui aide à arriver en boîte de réception.

⚠️ **Obligatoire** : mets toujours un en-tête **`Message-ID`** ET **`Date`** (Gmail refuse les mails sans — RFC 5322). nodemailer les ajoute seul ; en Python il faut les mettre explicitement.

Python :
```python
import smtplib
from email.message import EmailMessage
from email.utils import make_msgid, formatdate
m = EmailMessage()
m["From"] = "app@example.com"          # DOIT être une adresse @example.com
m["To"] = "destinataire@example.com"
m["Subject"] = "Sujet"
m["Date"] = formatdate(localtime=True)                 # requis
m["Message-ID"] = make_msgid(domain="example.com")   # requis
m.set_content("Corps du message")
s = smtplib.SMTP("smtp.example.lan", 25, timeout=15); s.starttls(); s.send_message(m); s.quit()
```
Node :
```js
const t = require("nodemailer").createTransport({host:"smtp.example.lan",port:25,secure:false,requireTLS:true});
await t.sendMail({from:"app@example.com", to:"x@y.z", subject:"...", text:"..."});
```

## Recherche web — tu l'AS

Tu **disposes bien de la recherche web**. Les outils **`WebSearch`** (chercher des pages) et
**`WebFetch`** (lire une URL précise) sont **pré-autorisés** dans cet environnement. 
➡️ **Utilise-les normalement.** Ne dis **jamais** « je ne peux pas chercher sur le web » : c'est faux.

Si une demande de permission apparaît malgré tout, elle est à **accorder** (l'outil est légitime).

Fallback (seulement si `WebSearch` échoue réellement) : génère un prompt pour ChatGPT demandant une
liste de liens (« une URL réelle par ligne + description »), demande à l'utilisateur de coller la
réponse, puis lis les URLs avec **`WebFetch`**.

## À ne pas faire
- Ne crée rien en dehors de `/workspace` (seul dossier persistant).
- **Ne crée rien à la racine de `/workspace`** ni de dossier frère au projet courant : tout se
  passe dans le dossier du projet de la session.
- Ne mets pas d'informations sensibles dans une app `public: true` (accessible à tous).
