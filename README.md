# Probably

[![Build and release](https://github.com/asomervell/probably/actions/workflows/deploy.yml/badge.svg)](https://github.com/asomervell/probably/actions/workflows/deploy.yml)
[![MIT license](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

A self-hosted personal finance application built with Go, HTMX and PostgreSQL.
It combines a double-entry ledger with bank connections, transaction rules,
recurring-payment tracking and optional AI assistance.

This project is shared as-is for self-hosting, learning and adaptation. No hosted
service, Google Cloud account or access to the original author's secrets is
required. Bank connections and AI features need your own provider credentials.

## Start locally with Docker

You need Git, Docker with Compose, and OpenSSL. The first build downloads Go
modules and container images, so it can take a while.

```sh
git clone https://github.com/asomervell/probably.git
cd probably
sh scripts/setup-env.sh
docker compose up --build -d
```

Open [http://localhost:8080](http://localhost:8080) and register your own account.
There is no shared development login. The setup script generates unique secrets
in an ignored `.env` file with private permissions; rerunning it leaves an
existing configuration unchanged.

The app and database ports bind to localhost. PostgreSQL data persists in the
`pgdata` Compose volume when containers stop.

```sh
docker compose logs -f app  # inspect startup or application errors
docker compose down         # stop containers; keep database data
```

Back up your database before upgrading. `docker compose down -v` permanently
removes the database volume, so do not use it when you want to keep your records.
Retain `.env` for the same installation: generating a different password does not
change the password already stored in an existing PostgreSQL volume.

## Run from source

Use the Go version declared in [go.mod](go.mod) (currently 1.25.4 or newer).
Start the provided PostgreSQL container, then run from the repository root so
static assets and `.env` can be found:

```sh
sh scripts/setup-env.sh
docker compose up --build -d db
go run ./cmd/server
```

Alternatively, supply an existing PostgreSQL instance through `DATABASE_URL` and
provide a unique `SESSION_SECRET` of at least 32 bytes. Compose supplies the official PostgreSQL 18 image. BM25 search through
`pg_textsearch` is optional; migrations and queries fall back to PostgreSQL's
built-in full-text search when it is absent. `db.Dockerfile` is available for an
optional extension-enabled image. Startup applies database migrations.
The server loads `.env` automatically. `PGPASSWORD` keeps the database password
out of the URL and supports passwords containing URI-reserved characters.

The default runtime mode runs the web server and background workers together.
Set `RUNTIME_MODE=app` or `RUNTIME_MODE=worker` to run them separately.

## Features and optional integrations

| Area | Capabilities | Configuration |
| --- | --- | --- |
| Ledger | Accounts, double-entry transactions, transfers, tags and rules | PostgreSQL |
| Recurring payments | Patterns and subscription tracking | See [feature documentation](docs/features/README.md) |
| Bank sync | Teller, Plaid and Akahu integrations | Your own provider account and credentials |
| AI assistance | Categorization, insights, chat and statement processing | Your own supported model-provider key |
| MCP | Connect a compatible assistant to your installation | [Claude setup](docs/claude-code/README.md) or [ChatGPT setup](docs/chatgpt-app-setup.md) |

Start with [.env.example](.env.example). Optional integration values are empty.
The longer [.env.1p](.env.1p) lists additional settings and can be adapted to your
own 1Password vault with `make env-1password`; it is not required for local setup.
See [internal/config/config.go](internal/config/config.go) for accepted settings
and defaults. Anthropic is the default text-model route; other providers can be
selected with `LLM_DEFAULT_MODEL`.

Only configure integrations you intend to use. Connecting a bank, processing a
statement or using AI can send financial data to the provider you select.

## Configuration and data

| Setting | Purpose |
| --- | --- |
| `DATABASE_URL` | PostgreSQL connection string; required |
| `PGPASSWORD` | Password for host-side PostgreSQL clients when absent from the URL |
| `POSTGRES_PASSWORD` | Password used when initializing the local Compose database |
| `SESSION_SECRET` | Unique random signing key, at least 32 bytes; required |
| `ENVIRONMENT` | Local template uses `development`; use `production` behind HTTPS |
| `BASE_URL` / `COOKIE_DOMAIN` | Public origin and cookie scope for your installation |
| `STORAGE_TYPE` | Local, GCS or S3 storage; local is the default |

Financial records live in PostgreSQL, not in a desktop application-support
folder. Uploaded files and logos use the configured storage backend. Back up both
the database and any external or local file storage you use.

For a publicly reachable installation, configure HTTPS, the correct origin and
cookie scope, and production settings before exposing it. The local Compose
configuration is intended for localhost. Never commit `.env`, certificates,
private keys, exported financial data or internal session logs.

## Development and contribution

```sh
make env                       # generate local .env if absent
make build-server              # compile the server into bin/
go test ./internal/config ./internal/auth ./internal/db ./cmd/util ./internal/handlers ./internal/mcp
python3 .github/actions/semver/test.py
python3 .github/actions/release-notes/test.py
```

Some integration tests require an isolated PostgreSQL database and
`TEST_DATABASE_URL`; they skip when that configuration is absent. Never point
integration tests at a database containing real financial records.

The optional `install.sh` source installer uses the same local configuration,
keeps assets with the checkout, and refuses to overwrite local source edits.
It does not provision PostgreSQL for you.

The native desktop entry point uses Wails; its build requires the corresponding
platform tools. The server path above is the simpler starting point.
See [CONTRIBUTING.md](CONTRIBUTING.md) for the repository layout and change process.

## Releases and hosting

GitHub Actions builds and publishes server releases without cloud credentials.
A server binary still needs its configuration, PostgreSQL and the matching
`static/` assets; a release download is not a complete hosted installation.

Cloud Run deployment is an optional template, disabled by default. Only enable
it for your own project if you need it; see [the deployment guide](.github/DEPLOYMENT.md).

## License

[MIT](LICENSE). Third-party dependencies retain their own licenses and notices.
