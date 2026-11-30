# Contributing

Start with the local setup in [README.md](README.md). You do not need an original
maintainer's 1Password vault, Google Cloud account or provider credentials to
build the server and run its focused tests.

## Layout

- `cmd/server`: server and worker entry point.
- `cmd/util`: migrations and development utilities.
- `internal/handlers` and `internal/views`: HTTP behavior and server-rendered UI.
- `internal/models` and `internal/db/migrations`: persistence and schema changes.
- `internal/sync`: bank-provider integrations.
- `cmd/ui-bundles` and `static`: MCP UI sources and generated/static assets.
- `docs/features`: feature guides.

Fork the repository, create a branch and keep changes focused. Explain the
behavior changed and the checks you ran in your pull request. Use conventional
commit messages such as `fix(auth): ...` or `feat(transactions): ...`.

Run `gofmt` on changed Go files, the relevant package tests, and a server build.
The README lists the focused application and release-script checks used in CI.
Database integration tests must use a disposable database. Add migrations using
the repository's Goose conventions; do not alter migrations already applied to
existing installations without considering upgrades.

Keep real financial information, `.env`, provider secrets, certificates and
internal agent/session logs out of commits and issue attachments. Use synthetic
fixtures when describing a bug. Do not include credentials or private records in
public issues. Optional cloud deployment stays disabled unless an operator
explicitly configures and enables it.
