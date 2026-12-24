# Audit — December 2026

High-level health check after ~2 years of no activity (last commit `d38cbbe`, 2024-08-15).
Static review, plus a test baseline on the pinned stack (below).

## Summary

The codebase is small (~7k lines of JS), coherent and well tested in places. The main problem is
age: the runtime (Node 15) and most dependencies are end-of-life, CI no longer runs on GitHub's
current runners, and `npm audit` reports **140 vulnerabilities (27 critical, 85 high)** in the
lockfile.

## What works today

- `npm ci` installs cleanly on the pinned stack (Node 15 / npm 7), incl. `patch-package` and the `src/lib` submodule.
- The test suite runs against MongoDB 4.2 and is mostly green (see baseline below): auth, users,
  articles, collections, tags, topics, storage, diary specials, analytics, Joi extensions and utils.
- Code structure is clean and consistent (router / controller / model per resource, absolute imports,
  shared Joi validation), which makes incremental upgrades feasible.
- Not verified here: running the dev server against real config, anything that needs Fibery,
  Cloudinary, Mailchimp or Google OAuth credentials, and the deploy path.

## Test baseline (2026-12-16)

Run on the pinned stack: Node 15.14.0 / npm 7.7.6, MongoDB 4.2 (Docker), `src/lib` submodule at
`8c4b929`, `npm ci` clean (172 audit warnings after install). Re-run after merging `master` at `72a34bb` (X/Y Games, #127): same result. No `FIBERY_TOKEN`, and the
sandbox couldn't reach `wir.fibery.io`.

Result over 4 runs: **136–145 passing, 5 pending, 2–4 failing.** Total count varies because a
failing `before all` hook skips the rest of that suite.

| Test | Status | Cause |
|------|--------|-------|
| Fibery State Constructors: sidebar / main page (2 tests) | ❌ every run | Call live Fibery (`/api/storage/fibery/*`). Need `FIBERY_TOKEN` + network. Expected 404, got 500. Integration tests, not unit tests. |
| Auth API `before all` (`dropDatabase` of undefined) | ✅ fixed | Was flaky (2/4): `dropData` used the connection before it was open. `dropData` now waits for `waitForConnection()` from `src/db`. |
| LocalizedArticle: dup slug | ✅ fixed | Was flaky (1/4): model tests called `Model.ensureIndexes()` without `await`, so the unique index wasn't always built yet. Also, the testing-mode DB drop on connect is now awaited instead of running in the background. |
| 5 pending | — | Already `it.skip`/pending in the code (collection dup slug, video/text image checks, author bio). |

With both fixed, the baseline is stable: **145 passing, 5 pending, 2 failing (Fibery only)** over 8 consecutive local runs. In CI, where `FIBERY_TOKEN` is set, the Fibery tests pass too: **147 passing, 5 pending, 0 failing**.

## Findings

### 🔴 Critical / blocking

| # | Area | Finding |
|---|------|---------|
| 1 | Runtime | Node 15 / npm 7 pinned (`.nvmrc`, `engines`, `Dockerfile FROM node:15`). Node 15 has been EOL since mid-2021. Target: Node 22 LTS (or 24). |
| 2 | CI | `.github/workflows/test.yaml` uses `ubuntu-20.04` (runner image retired), `actions/checkout@v2`, `setup-node@v1`, deprecated `::set-output`, MongoDB 4.2. Runs sat in `queued` with no runner. **Fixed:** `ubuntu-latest`, `checkout@v4` with submodules, `setup-node@v4` reading `.nvmrc`, MongoDB 4.2 as a service container, runs on pushes to `master` and on PRs. |
| 3 | Deps | 140 known vulnerabilities in `package-lock.json` (up from 104 before #127 regenerated the lockfile), incl. `passport <0.6` (session fixation), `express`/`send`/`path-to-regexp`/`qs`, `request`/`tough-cookie`, `xml2js`, `jsonwebtoken@8`. |
| 4 | Loader | `esm` (runtime ES-module loader) is unmaintained since 2019 and breaks on modern Node. Needs replacing (native ESM, or Babel/tsx/SWC build). |

### 🟠 High

| # | Area | Finding |
|---|------|---------|
| 5 | Deps | `request` is deprecated (used in `src/api/files`); replace with native `fetch` / `undici` streams. |
| 6 | Deps | Mongoose 5 → 8 (and MongoDB server 4.2 → 7/8) — breaking changes: callbacks removed from `connect`, `useNewUrlParser`/`useFindAndModify` gone, `connect-mongo@3` API changed (v5 uses `MongoStore.create`). |
| 7 | Deps | `@hapi/joi@15` → `joi@17`; `joigoose` is patched via `patch-package` and may not support newer Joi — the Joi↔Mongoose bridge needs a decision. |
| 8 | Security | `src/api/files`: query params `w`, `h`, `f` go unvalidated into a filesystem path and into GraphicsMagick. It's hard to exploit as written (the path segment starts with the `secret` param), but it should be whitelisted (numeric w/h, `f ∈ {png,jpg,jpeg,webp}`). |
| 9 | Security | Session cookie is `httpOnly: false`, `secure: false`; `cors()` is fully open. Review together with how the frontend authenticates. |
| 10 | Infra | Deployment is rsync + pm2 to specific hosts (`dev.wir.by`, `wir.by`), with a manual `.bashrc` caveat. Production is **live on these servers**, so every runtime/deploy change must be backwards-compatible and rolled out to dev first. |

### 🟡 Medium / cleanup

- Tooling is 4–6 majors behind: ESLint 5 (+ `babel-eslint`, now `@babel/eslint-parser`), Prettier 1,
  Mocha 5, Husky 1, lint-staged 7, nodemon 1, nyc 14; Coveralls badge/script likely dead.
- Duplicate Babel config (`.babelrc` and `babel.config.js`), targeting Node 10.
- `google-spreadsheet` dependency appears unused (no imports found).
- `fibery-unofficial@0.2` — check against Fibery's current API; the code already has workarounds
  for changed Fibery responses (`src/services/fibery/index.js`).
- `multer@2.0.0-alpha.6` — pre-release; stable `multer@2` exists now.
- `ejs@2` (vulnerable versions), `gm` requires a system GraphicsMagick (consider `sharp`).
- Mailchimp v3 wrapper library is unmaintained; Mailchimp has an official SDK.
- `src/lib` submodule is pinned at `8c4b929`, upstream HEAD is `ccd439e` — check what changed.
- Postman collection + README "run in postman" docs are likely stale; consider OpenAPI or drop.
- Error handling: `uncaughtException` is caught and swallowed (process keeps running in an unknown state).
- No `.env`-based config for Mongo URL / secrets; everything goes through a secret JSON file.
  Fine, but env-var overrides would make Docker/hosted deploys simpler.

## Decisions (answered by the owner, 2026-12-16)

- **Production is live** on the existing servers (`dev.wir.by` staging, `wir.by` production), deployed with rsync + pm2. Every step below ships to staging first; nothing may break the running site.
- **Fibery stays** the content source of truth. The Fibery integration is kept and modernized, not replaced. The Fibery tests should run in CI using the existing `FIBERY_TOKEN` secret.
- **Migrate to TypeScript** as part of the refresh.
- **Keep all features** (games, diary specials, Mailchimp, Cloudinary uploads). Nothing is removed for now.

## Suggested refresh order

Each step should leave the test suite green and be deployed to staging before the next one.

1. ~~**Make it run today**~~: done, baseline above; flaky DB races fixed.
2. ~~**Fix CI**~~: done. Follow-ups: match the MongoDB service version to production once known (step 3); formatting errors fixed and lint added to CI (36 `import/no-cycle` warnings left to untangle); consider moving the Fibery tests (they pass in CI with the repo secret) to a separate integration job.
3. **New servers**: checked; both VMs will be replaced rather than upgraded. Two fresh VMs (staging, production) running Docker + Caddy, set up from [`infra/`](../infra/README.md) with the current code first, so only the servers change. MongoDB is on Atlas and stays there. Staging moves first.
4. **TypeScript + current Node LTS** (24 or 26: Node 22 reaches end of life in April 2027): replace `esm` + `module-alias` + Babel with a TypeScript toolchain (`tsc` build to `dist/`, `tsx` for dev and scripts), using `paths` for the existing absolute imports from `src/`. Convert gradually: enable `allowJs` first, then move files to `.ts` resource by resource, starting with `utils/` and `constants/`. Update the Dockerfile to run the build output.
5. **Security deps**: express 4.21+ (or 5), passport 0.7, jsonwebtoken 9, drop `request`, update `ejs`, `multer`.
6. **Data layer**: Mongoose 8 (ships its own types) + connect-mongo 5, and a MongoDB server upgrade on the live servers if needed; resolve joi/joigoose (Joi 17 has types; consider replacing joigoose with typed Mongoose schemas).
7. **Fibery integration**: check `fibery-unofficial@0.2` against Fibery's current API, consider calling the API directly with typed queries, and remove the old response workarounds if they're no longer needed.
8. **Tooling**: ESLint 9 flat config with `typescript-eslint`, Prettier 3, Mocha 10/11 or Vitest, Husky 9, lint-staged 15.
9. **Hardening**: validate `/api/files` params, cookie flags, CORS allowlist (check what the frontend needs first, since prod is live).
10. **Deploy**: moved into step 3. Left to do: deploy from GitHub Actions instead of by hand.

## Still open

- MongoDB version and tier on Atlas, and whether staging and production share a cluster (step 6).
- Whether the frontend relies on the non-`httpOnly` session cookie or open CORS (step 9).
