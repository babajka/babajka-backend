# CLAUDE.md

@AGENTS.md

## Claude-specific notes

- The project is being refreshed after ~2 years of inactivity (last commit: Aug 2024). Check
  `docs/AUDIT.md` for the known issues, the owner's decisions (prod is live, keep Fibery, migrate
  to TypeScript, keep all features) and the upgrade order before starting larger work.
- Before running tests, make sure the `src/lib` submodule is checked out and a local `mongod` is
  available; if not, say so instead of skipping silently.
- Cloud sessions: the `babajka-backend` environment's setup script installs Node 15.14 at
  `/opt/node-v15.14.0-linux-x64` and runs `npm ci`. Use `export PATH=/opt/node-v15.14.0-linux-x64/bin:$PATH`.
  MongoDB isn't preinstalled: start `dockerd` in the background, then `docker run -d -p 27017:27017 mongo:4.2`.
- The Fibery token is a network secret that the proxy adds to requests to `wir.fibery.io`; no env var
  holds it. Run tests with a placeholder: `FIBERY_TOKEN=proxy-injected npm test`.
