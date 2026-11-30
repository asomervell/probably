# AGENTS.md

Instructions for agents and contributors working in this repository.

## Local setup

```sh
sh scripts/setup-env.sh
docker compose up --build -d db
go run ./cmd/server
```

Use the Go version in `go.mod`. The setup script creates an ignored `.env` with
unique database and session credentials. It never overwrites existing values.
No maintainer cloud account, 1Password vault or provider key is needed for this
setup. Register your own account; there is no default login.

`make env` uses the same local setup. `make env-1password` is an optional path for
operators who have adapted `.env.1p` to their own vault. Do not request the
maintainer's secrets. Configure your own provider credentials only for features
you intend to exercise.

## Architecture

| Component | Entry point |
| --- | --- |
| Web server and workers | `cmd/server/main.go` |
| Utilities and migrations | `cmd/util/main.go` |
| Native desktop shell | `main.go` (Wails) |
| HTTP handlers and views | `internal/handlers`, `internal/views` |
| Models and migrations | `internal/models`, `internal/db/migrations` |
| MCP tools and API | `internal/mcp` |

`RUNTIME_MODE=both` is the default. Set `app` or `worker` to run them separately.
Startup applies Goose migrations to the configured PostgreSQL database.

## Checks

```sh
go test ./internal/config ./internal/auth ./internal/db ./cmd/util ./internal/handlers ./internal/mcp
go build ./cmd/server ./cmd/util
python3 scripts/setup-env_test.py
python3 scripts/install_test.py
python3 .github/actions/semver/test.py
python3 .github/actions/release-notes/test.py
```

Run `gofmt` on changed Go files. Database integration tests need a disposable
`TEST_DATABASE_URL`; never use a real financial database for tests. Do not run
cloud setup scripts or create public tunnels as part of ordinary local checks.

## Secrets and privacy

Keep `.env`, certificates, keys, actual financial records and agent session logs
out of Git. `.env.example` contains only empty credential fields. `.env.1p`
contains optional secret-store references, not real values. Use synthetic test
data. Do not reintroduce old repository history removed for privacy.

Manual development seeding is opt-in, requires `ENVIRONMENT=development` and a
unique `DEV_SEED_PASSWORD` (16–72 bytes), and is never appropriate for production.

## Releases and deployment

The default GitHub workflow builds and releases the project. Cloud deployment is
disabled unless an operator sets `ENABLE_CLOUD_DEPLOYMENT=true` and supplies the
variables in `.github/DEPLOYMENT.md`. Do not enable billing or deploy a maintainer's
cloud resources to test an open-source change.

Use conventional commit messages and keep changes focused. Open a pull request
with the behavior changed and checks performed. The project is MIT licensed;
preserve third-party notices.
