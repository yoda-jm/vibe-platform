# The platform, from the developer's side

This environment runs in a container, on a dedicated machine, behind a reverse proxy (Traefik,
automatic HTTPS). Each app is a folder under `/workspace`.

## Publishing an app
In the app's folder, create a **`.deploy.json`** file:
```json
{ "name": "my-app", "subdomain": "my-app", "type": "static", "dir": ".", "port": 80, "public": true }
```
- `type: "static"`: a site made of files (HTML/CSS/JS), served as is.
- `type: "dockerfile"`: a dynamic app. Provide a `Dockerfile`; the server listens on
  `0.0.0.0`, on the port given by the `PORT` environment variable.
- `dir`: subfolder to publish. It must exist and stay inside the app's folder.
- `public: true`: reachable from the Internet; `false`: local network only.

About a minute later, the app is online at `https://<subdomain>.app.example.com`.
To take it down, delete `.deploy.json`.

## Persistent data
If a `dockerfile` app writes data that must survive a new deployment:

1. Write it to a `data/` subfolder of the project (`/app/data` if your WORKDIR is `/app`).
2. Add `data/` to a `.dockerignore`.
3. Declare the path in `.deploy.json`: `"data": "/app/data"`.

The platform mounts separate storage at that path, outside `/workspace`. On the first
deployment, it copies the contents of your `data/` there; from then on, that storage is the
source of truth.

For starting data, commit a template file that your code copies into `data/` only if the folder
is empty.

## Remember
- Keep everything under `/workspace`: it is the only persistent space.
- Put nothing sensitive in a `public: true` app.
