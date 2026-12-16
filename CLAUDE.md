# CLAUDE.md

@AGENTS.md

## Claude-specific notes

- The project is being refreshed after ~2 years of inactivity (last commit: Aug 2024). Check
  `docs/AUDIT.md` for the known issues, the owner's decisions (prod is live, keep Fibery, migrate
  to TypeScript, keep all features) and the upgrade order before starting larger work.
- Before running tests, make sure the `src/lib` submodule is checked out and a local `mongod` is
  available; if not, say so instead of skipping silently.
