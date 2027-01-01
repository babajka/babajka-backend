# Servers

**Status: draft, not used by the live servers yet.** They still run pm2 + nginx (`bin/deploy/`).

Two Ubuntu LTS VMs, staging (1 GB RAM) and production (2 GB). Each runs three containers:

| Container  | What it does                                                                                     |
| ---------- | ------------------------------------------------------------------------------------------------ |
| `caddy`    | HTTPS (certificates are automatic), routing, compression; serves RSS, audio, sitemap and the map |
| `frontend` | babajka-frontend, port 3000, internal only                                                       |
| `backend`  | this repo, port 8080, internal only                                                              |

MongoDB is hosted on Atlas. VMs are disposable: to upgrade Ubuntu, create a new VM and move to it
with the checklist below. Images are built in CI, never on the VM (staging is too small).

| File                   | Purpose                                                         |
| ---------------------- | --------------------------------------------------------------- |
| `setup-vm.sh`          | Prepares a fresh VM (Docker, firewall, swap, automatic updates) |
| `compose.yaml`         | The three containers                                            |
| `caddy/`               | Domains and routes for each server                              |
| `deploy.sh`            | Switches an app to an image tag; reverts if it's unhealthy      |
| `env.example`          | Template for `/srv/wir/.env` (no secrets)                       |
| `frontend.Dockerfile`  | Draft, to be moved to babajka-frontend                          |

## Everyday tasks

Deploy or roll back (a tag is a full commit SHA; `/srv/wir/deploy.log` lists earlier ones):

```bash
ssh wir@SERVER /srv/wir/deploy.sh backend COMMIT_SHA
```

Logs:

```bash
ssh wir@SERVER 'cd /srv/wir && docker compose logs --tail 100 -f backend'
```

Update Caddy (monthly; Ubuntu and Docker update themselves):

```bash
ssh wir@SERVER 'cd /srv/wir && docker compose pull caddy && docker compose up -d caddy'
```

After changing `caddy/`, `compose.yaml` or `deploy.sh`: copy this directory to the VM, run
`setup-vm.sh` again, then `docker compose up -d` and
`docker compose exec caddy caddy reload --config /etc/caddy/Caddyfile`.

## Moving to a new VM

Do staging completely first and leave it running for a few days. Then repeat for production.

### 1. Before

- [ ] Compare the live nginx config with `caddy/` (these routes come from a 2020 copy):
      `sudo nginx -T` on the old server.
- [ ] List cron jobs on the old server: `crontab -l` and `sudo crontab -l`.
- [ ] List DNS records, including `AAAA` (IPv6) and the `www.`, `api6.` and `dev6.` names.
- [ ] Lower the DNS TTL to 5 minutes, at least a day ahead.
- [ ] Back up the Atlas database with `mongodump` (the free tier has no backups).
- [ ] Atlas: add the new VM's IP to the access list. Staging and production are separate Atlas projects.
- [ ] Images for both apps are on ghcr.io, and either public or the VM is logged in to ghcr.io.

### 2. Prepare the new VM

- [ ] Create it with your SSH key, then:

```bash
rsync -r infra/ root@NEW_IP:/root/infra/ && ssh root@NEW_IP bash /root/infra/setup-vm.sh staging
```

- [ ] Copy the secret JSON to `/srv/wir/secrets/secret.json`, owned by `wir`, mode 600.
- [ ] Copy the backend's static directory (RSS, audio) to `/srv/wir/data/static/`.
      Skip `images-cache`: it refills from Fibery.
- [ ] Copy `sitemap.xml` and the Google verification file, where they exist, to `/srv/wir/data/site/`.
- [ ] Production only: copy the `babajka-legends-map` build from the **old staging** server to
      `/srv/wir/data/map/`.
- [ ] Everything under `data/` belongs to `wir`: `chown -R wir:wir /srv/wir/data`.
- [ ] Deploy both apps with `deploy.sh`, then `cd /srv/wir && docker compose up -d`.

### 3. Test it before anyone else sees it

It uses self-signed certificates at this point, hence `-k`:

```bash
curl -k --resolve dev.wir.by:443:NEW_IP https://dev.wir.by/be
```

- [ ] To click through the site, point the domains at the new IP in your own `/etc/hosts`. Browsers
      that remember the site's HSTS setting refuse self-signed certificates: use a fresh profile.
- [ ] Check: home page, an article with images, RSS, an audio file, login, publishing from Fibery.
      The database is the live one for that environment, so changes are real.

### 4. Get real certificates before switching

This avoids any time without valid HTTPS. On the **old** server, add this to every HTTPS `server`
block whose domain is moving, then reload nginx:

```nginx
location /.well-known/acme-challenge/ {
    proxy_pass http://NEW_IP;
    proxy_set_header Host $host;
}
```

- [ ] On the new VM, set `CADDY_GLOBAL_OPTIONS=` (empty) in `/srv/wir/.env` and run
      `docker compose up -d caddy`.
- [ ] `docker compose logs caddy` shows `certificate obtained successfully` for each domain, and the
      `curl` above works without `-k`.

### 5. Switch

- [ ] Copy the static directory once more, to catch recent changes.
- [ ] Point the DNS records (`A` and `AAAA`) at the new VM.
- [ ] Move any cron jobs you still need, so that they run on one server only. Not the
      `babajka-analytics` ones: they are being retired (see below).
- [ ] Watch the logs of both servers. **Rollback:** point DNS back; the old server is unchanged. New
      RSS or audio files would have to be copied back.

### 6. After 1–2 weeks

- [ ] No more traffic in the old server's logs.
- [ ] Remove the old IP from the Atlas access list.
- [ ] Rotate the secrets that were on the old server. A new session or JWT secret logs everyone out.
- [ ] Destroy the old VM. For old staging, only after `map.wir.by` has moved too.
- [ ] Restore the DNS TTL.

## Differences from the old nginx setup

- `www.` addresses redirect to the plain domain instead of serving a second copy of the site.
- `map.wir.by` moves from staging to production, because it's a public site.
- `diary.wir.by` redirects every path to `wir.by/diary`, not just `/`.
- The `babajka-analytics` cron jobs are not moved. They copied Yandex page views into MongoDB for
  admins' article responses, which the current frontend doesn't show. The last numbers stay in the
  `contentanalytics` collection.
- `api6.wir.by` and `dev6.wir.by` are dropped: the normal names can work over IPv6 too.
