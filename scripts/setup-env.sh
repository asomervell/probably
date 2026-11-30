#!/bin/sh
# Create local configuration without a cloud account or secret-manager CLI.
set -eu

REPO_DIR=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
ENV_FILE="$REPO_DIR/.env"

if [ -L "$ENV_FILE" ]; then
    echo "Refusing to write through a .env symlink." >&2
    exit 1
fi
if [ -e "$ENV_FILE" ]; then
    if [ ! -f "$ENV_FILE" ]; then
        echo ".env must be a regular file." >&2
        exit 1
    fi
    chmod 600 "$ENV_FILE"
    echo ".env already exists; its values were left unchanged."
    exit 0
fi
if ! command -v openssl >/dev/null 2>&1; then
    echo "OpenSSL is required to generate local secrets." >&2
    exit 1
fi

DB_PASSWORD=$(openssl rand -hex 24)
SESSION_KEY=$(openssl rand -hex 32)
umask 077
# Refuse to overwrite a file created concurrently by another process.
(
    set -C
    sed -e "s/^POSTGRES_PASSWORD=$/POSTGRES_PASSWORD=$DB_PASSWORD/" \
        -e "s/^PGPASSWORD=$/PGPASSWORD=$DB_PASSWORD/" \
        -e "s/^SESSION_SECRET=$/SESSION_SECRET=$SESSION_KEY/" \
        "$REPO_DIR/.env.example" > "$ENV_FILE"
)
echo "Created a private .env with unique database and session credentials."
echo "Next: docker compose up --build -d, then open http://localhost:8080"
