# AGENTS.md

Guidance for AI coding agents (Claude Code, Codex, Cursor, etc.) working in this repository.
Human-facing docs live in `README.md`; the current health check is in `docs/AUDIT.md`.

## What this is

Backend API for **Wir.by** (Belarusian culture/history media). Express 4 + MongoDB (Mongoose 5).
Editorial content is authored in **Fibery** (`wir.fibery.io`) and imported/published into Mongo
through this API; the frontend reads from `/api/*`. RSS feeds (incl. podcasts) are generated to
the static dir.

## Layout

```
index.js / esm.js     entry: esm loader + module-alias, connects DB, starts HTTP server
src/server.js         express app: cors, sessions (connect-mongo), passport, /auth, /api, error handler
src/config/           config.json defaults, merged with a secret JSON (--secret-path)
src/auth/             passport: local (email/password), Google OAuth, JWT; requireAuth/verifyPermission
src/api/<resource>/   index.js (router) + controller.js + model.js (+ *.tests.js)
  article/            articles, localized/ (per-locale), collection/, analytics/
  storage/            key/value docs: main page, sidebar, "state constructors"
  tag/, topic/        taxonomy (authors, personalities, brands, themes, ...)
  specials/diary/     "diary" special project
  game/               fortune, tinder, xy mini-games (xy content comes from Fibery)
  files/              image proxy to Fibery files + resize via GraphicsMagick, disk cache
  user/, mail/ (Mailchimp), core/ (Cloudinary uploads), metrics/
src/services/         fibery/ (queries + formatters), rss, mail, cloudinary
src/utils/            joi extensions, validation, api helpers, testing helpers
src/db/scripts/       one-off CLI scripts (init-db, import, grant-permissions, set-password)
src/lib/              git submodule -> github.com/babajka/lib (shared utils)
```

## Conventions

- **Absolute imports from `src/`**: `import config from 'config'`, `import { Article } from 'api/article'`.
  Resolved by `module-alias`/`esm` at runtime and `babel-plugin-module-resolver` in tests/scripts.
  Never write `../../` chains across top-level folders.
- Validation uses `@hapi/joi` v15 + `joigoose` (patched via `patches/`); custom Joi types live in
  `src/utils/joi/`.
- Errors: throw `node-http-error` (`new HttpError(status)`) or `ValidationError`; the error
  middleware in `src/server.js` turns them into `{ error }` JSON. Respond via `sendJson(res)(data)`.
- Protected routes: `requireAuth, verifyPermission('<permission>')`. Permissions are in
  `src/constants/permissions.js` (`user < author < contentManager < admin`).
- Style: ESLint `airbnb-base` + Prettier (100 cols, single quotes, es5 trailing commas). Test titles
  must match `should ...` / `[prefix] should ...`; suites start with a capital letter.
- Tests sit next to code as `*.tests.js` (mocha + chai + supertest; helpers in `src/utils/testing.js`).

## Running things

```bash
git submodule update --init   # required: src/lib
npm ci                        # postinstall applies patch-package
npm start                     # dev server on :8080 (nodemon); default config, local mongo
npm test                      # all *tests.js; needs mongod on 127.0.0.1:27017
npm run test:subset -- /api/tag
npm run lint
```

- No local mongo? `docker run -d --name mongo8 -p 27017:27017 mongo:8.0` (version used in CI, staging and production).
- Expected today: everything passes except 2 `Fibery State Constructors` tests, which need
  `FIBERY_TOKEN` and network access to Fibery. With both (as in CI), all 147 tests pass. See `docs/AUDIT.md`.
- CI needs an explicit `npm run patch-package` after `npm ci`: npm 7.0.x skips `postinstall` there.
- In model tests, always `await Model.ensureIndexes()` after `dropData()`, or unique-index tests get flaky.
- CI runs `npx eslint index.js src/` (no `--fix`); keep it at 0 errors. 36 `import/no-cycle` warnings remain.
- Tests use DB `babajkatest` and **drop it** on connect (`NODE_ENV=testing`). Never point tests at a real DB.
- Some tests hit live Fibery and need `FIBERY_TOKEN` in env.
- `/api/files` needs GraphicsMagick (`gm`) installed.
- `package.json` pins Node 15 / npm 7 (`.nvmrc` v15.4). Modern Node may not run the stack as-is
  until the upgrade in `docs/AUDIT.md` is done; verify before claiming something works.

## Config & secrets

- Defaults: `src/config/config.json` (placeholders "MUST BE SET IN BABAJKA SECRET CONFIG").
- Real values come from a JSON passed as `--secret-path=...` (gitignored `*secret*.json`), plus
  env `PORT`, `FIBERY_TOKEN`. `.env` holds `GH_TOKEN` for deploy status only.
- Never commit secrets, never print them in logs, never invent values for them.

## Deploy (be careful)

`npm run deploy-{dev,prod}-from-local` rsyncs to `dev.wir.by` / `wir.by` over SSH and restarts
pm2 (`pm2-config.json`). New Docker-based servers are being prepared in
[babajka/deploy](https://github.com/babajka/deploy); CI publishes this repo's image for them.
**Do not run deploy scripts, touch the servers, or run `src/db/scripts/*` against non-local
databases unless the user explicitly asks.**

## Working agreements

- Keep changes small and focused; one concern per commit/PR.
- Run lint + the relevant test subset before declaring done; say plainly if you couldn't (e.g. no mongo).
- Production is live: changes must not break the running site and ship to staging (`dev.wir.by`) first.
- Upgrades: one major dependency (or tightly coupled group) at a time, with tests green in between.
- Update `CHANGELOG.md` only for user-visible changes; update this file when conventions change.
