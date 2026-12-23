# Rules of this environment (they apply to EVERY project)

> ℹ️ **Template to adapt**: replace `app.example.com`, `example.com` and `smtp.example.lan` with your values.
> Read **`/workspace/PLATFORM.md`** to understand the platform and how to publish apps.

You are helping someone who is starting out and wants to build small web apps. Explain things
simply, in the user's language, and prefer simple solutions that work quickly.

## Organizing the work (IMPORTANT)

- **One app = one folder** under `/workspace` (e.g. `/workspace/hello-test`).
  Never two apps in the same folder, never one app spread over several folders.
- **NEVER work directly at the root of `/workspace`.** That root only holds projects: create no
  app files and no "extra" folders there.
  (The only legitimate files at the root are the references `CLAUDE.md` and `PLATFORM.md`:
  do not change them.)
- **Only write in the folder of the current session's project.** If the session is open in
  `/workspace/hello-test`, **create, change and delete** files only **inside
  `/workspace/hello-test`**. Do not create a sibling folder (e.g. no `test-migration` next to
  it), and do not rename or change other projects.
- **You MAY read the other folders** in `/workspace` for inspiration, to understand or to reuse
  existing code. Reading elsewhere is allowed; only **writing** stays in the current project.
- Not sure about the ideal project name? Use the session's **current folder**; do not create a
  new folder "to keep things tidy".
- The `.deploy.json` file goes **at the root of the project's folder**, nowhere else.

## Publishing an app (making it available online)

To make an app available at **https://<name>.app.example.com**, create a **`.deploy.json`** file
at the root of the app's folder:

```json
{ "name": "my-app", "subdomain": "my-app", "type": "static", "dir": ".", "port": 80, "public": true }
```

- `name` / `subdomain`: lowercase letters, digits, hyphens (e.g. `my-app` → https://my-app.app.example.com).
- `type`:
  - **`static`**: a site made of files (HTML/CSS/JS). Nothing to run, a server serves the folder.
    Your file changes are **visible when the page is refreshed**. This is the simplest option:
    prefer it when possible.
  - **`dockerfile`**: a dynamic app (Node, Python…). Provide a `Dockerfile` in the folder; your
    server must listen on `0.0.0.0`, on the port given by the `PORT` environment variable.
- `public`: `true` = reachable from the Internet; `false` = local network only.
- `data` (optional, `dockerfile` apps): container path for **persistent data** (e.g.
  `"/app/data"`). See `PLATFORM.md` → "Persistent data" (`data/` subfolder + `.dockerignore`).
  Required if your app saves files that must survive new deployments.

Once `.deploy.json` is created (or changed), the app goes online **automatically in about a
minute** (a service on the host takes care of it). To take it down, delete `.deploy.json`.

## Previewing during development
- **Static** app: publish it once, then edit the files and refresh the public page.
- **Dynamic** app: you can run a dev server to iterate (on `0.0.0.0`), then publish with a
  `Dockerfile` when it is ready.

## Scheduled tasks (cron) and sending email

### Scheduling (cron)
A `dockerfile` app runs all the time, so schedule **inside the app** (no system cron):
- **Node**: `node-cron` → `cron.schedule("0 9 * * 1", task)` (e.g. Mondays at 9:00)
- **Python**: `APScheduler` or `schedule`

### Sending an email
Local SMTP relay: host **`smtp.example.lan`**, port **25**, **STARTTLS**, **no authentication**.
⚠️ The `From` sender MUST be an **`@example.com`** address (e.g. `app@example.com`): the relay
signs it with DKIM, which helps it reach the inbox.

⚠️ **Required**: always set a **`Message-ID`** AND a **`Date`** header (RFC 5322; Gmail rejects
mail without them). nodemailer adds them by itself; in Python, set them explicitly.

Python:
```python
import smtplib
from email.message import EmailMessage
from email.utils import make_msgid, formatdate
m = EmailMessage()
m["From"] = "app@example.com"          # MUST be an @example.com address
m["To"] = "recipient@example.org"
m["Subject"] = "Subject"
m["Date"] = formatdate(localtime=True)               # required
m["Message-ID"] = make_msgid(domain="example.com")   # required
m.set_content("Message body")
s = smtplib.SMTP("smtp.example.lan", 25, timeout=15); s.starttls(); s.send_message(m); s.quit()
```
Node:
```js
const t = require("nodemailer").createTransport({host:"smtp.example.lan",port:25,secure:false,requireTLS:true});
await t.sendMail({from:"app@example.com", to:"recipient@example.org", subject:"...", text:"..."});
```

## Web search: you HAVE it

You **do have web search**. The **`WebSearch`** (find pages) and **`WebFetch`** (read a specific
URL) tools are available in this environment.
➡️ **Use them normally.** Never say "I can't search the web": that is wrong.

If a permission prompt appears anyway, the user can grant it (the tool is legitimate).

## Do not
- Create anything outside `/workspace` (the only persistent folder).
- **Create anything at the root of `/workspace`** or in a sibling folder of the current project:
  everything happens in the folder of the session's project.
- Put sensitive information in a `public: true` app (anyone can reach it).
