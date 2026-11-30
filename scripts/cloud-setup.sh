#!/bin/bash
# Cloud development environment setup for Probably.
# Idempotent: safe to run multiple times.
# Uses the explicitly configured DATABASE_URL; never creates shared database credentials.
# Starts ngrok (if available/configured), runs migrations, and starts the server.

set -e
umask 077

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_DIR"

PORT="${PORT:-8080}"

# ---- colours ----
GREEN='\033[0;32m'; YELLOW='\033[1;33m'; BLUE='\033[0;34m'; BOLD='\033[1m'; NC='\033[0m'
info()    { echo -e "${BLUE}==>${NC} ${BOLD}$1${NC}"; }
success() { echo -e "${GREEN}==>${NC} ${BOLD}$1${NC}"; }
warn()    { echo -e "${YELLOW}==>${NC} ${BOLD}$1${NC}"; }

# ---- .env ----
if [ ! -f "$REPO_DIR/.env" ]; then
    if ! which op > /dev/null 2>&1; then
        warn "op CLI not found — install 1Password CLI to inject secrets"
        exit 1
    fi
    if [ -z "${OP_SERVICE_ACCOUNT_TOKEN:-}" ]; then
        warn "OP_SERVICE_ACCOUNT_TOKEN not set — set it in the Claude Code environment variables"
        exit 1
    fi
    info "Creating .env from 1Password..."
    op inject -i "$REPO_DIR/.env.1p" -o "$REPO_DIR/.env"
    success ".env created from 1Password"
fi

# Disable Stripe billing so the app starts without Stripe keys
if grep -q "^BILLING_ENABLED=true" "$REPO_DIR/.env"; then
    sed -i 's/^BILLING_ENABLED=true/BILLING_ENABLED=false/' "$REPO_DIR/.env"
fi

# Source .env so NGROK_DOMAIN / NGROK_AUTHTOKEN etc. are available
set -a
# shellcheck disable=SC1091
source "$REPO_DIR/.env" 2>/dev/null || true
set +a

# ---- database configuration ----
# Preserve the configured DSN. Local PostgreSQL can be started separately with
# docker compose up db -d after supplying a unique POSTGRES_PASSWORD.
if [ -z "${DATABASE_URL:-}" ] || [[ "$DATABASE_URL" == op://* ]]; then
    warn "Set DATABASE_URL to a configured PostgreSQL database before running setup"
    exit 1
fi
if [ -z "${SESSION_SECRET:-}" ] || [ "${#SESSION_SECRET}" -lt 32 ] || [[ "$SESSION_SECRET" == [cC][hH][aA][nN][gG][eE]-[mM][eE]* ]] || [[ "$SESSION_SECRET" == op://* ]]; then
    warn "Set a unique SESSION_SECRET of at least 32 bytes before running setup"
    exit 1
fi
chmod 600 "$REPO_DIR/.env"

# ---- ngrok ----
start_ngrok() {
    pkill -f "ngrok http" 2>/dev/null || true
    sleep 1

    NGROK_BIN=""
    if which ngrok > /dev/null 2>&1; then
        NGROK_BIN="ngrok"
    elif [ -x "/tmp/ngrok" ]; then
        NGROK_BIN="/tmp/ngrok"
    else
        warn "ngrok not found — webhook URLs will not be available"
        warn "To install: see https://ngrok.com/download"
        return 1
    fi

    if [ -n "${NGROK_AUTHTOKEN:-}" ]; then
        $NGROK_BIN config add-authtoken "$NGROK_AUTHTOKEN" > /dev/null 2>&1 || true
    fi

    local ngrok_args="http $PORT --log=stdout"
    if [ -n "${NGROK_DOMAIN:-}" ]; then
        ngrok_args="http $PORT --domain=$NGROK_DOMAIN --log=stdout"
        info "Starting ngrok with reserved domain: $NGROK_DOMAIN"
    else
        info "Starting ngrok (ephemeral URL)..."
    fi

    # shellcheck disable=SC2086
    $NGROK_BIN $ngrok_args > /tmp/ngrok.log 2>&1 &
    sleep 3
    return 0
}

get_ngrok_url() {
    curl -s http://localhost:4040/api/tunnels 2>/dev/null \
        | grep -o '"public_url":"https://[^"]*"' \
        | head -1 \
        | cut -d'"' -f4
}

update_env_webhooks() {
    local ngrok_url="$1"
    [ -z "$ngrok_url" ] && return

    # Update BASE_URL
    if grep -q "^BASE_URL=" "$REPO_DIR/.env"; then
        sed -i "s|^BASE_URL=.*|BASE_URL=$ngrok_url|" "$REPO_DIR/.env"
    else
        echo "BASE_URL=$ngrok_url" >> "$REPO_DIR/.env"
    fi

    # Write webhook URLs
    for provider in plaid teller akahu; do
        local upper_provider
        upper_provider=$(echo "$provider" | tr '[:lower:]' '[:upper:]')
        local webhook_key="${upper_provider}_WEBHOOK_URL"
        local endpoint="/api/$provider/webhook"

        if grep -q "^${webhook_key}=" "$REPO_DIR/.env"; then
            sed -i "s|^${webhook_key}=.*|${webhook_key}=$ngrok_url$endpoint|" "$REPO_DIR/.env"
        else
            echo "${webhook_key}=$ngrok_url$endpoint" >> "$REPO_DIR/.env"
        fi
    done

    # Plaid redirect URI
    if grep -q "^PLAID_REDIRECT_URI=" "$REPO_DIR/.env"; then
        sed -i "s|^PLAID_REDIRECT_URI=.*|PLAID_REDIRECT_URI=$ngrok_url/connections/callback/plaid|" "$REPO_DIR/.env"
    fi
}

# ---- build ----
info "Building server binary..."
CGO_ENABLED=0 go build -o /tmp/probably-server ./cmd/server 2>&1
success "Server built"

# ---- ngrok ----
NGROK_URL=""
if start_ngrok; then
    NGROK_URL=$(get_ngrok_url)
    if [ -n "$NGROK_URL" ]; then
        success "ngrok tunnel: $NGROK_URL"
        update_env_webhooks "$NGROK_URL"
    else
        warn "ngrok started but URL not yet available — check /tmp/ngrok.log"
    fi
fi

# ---- migrate ----
info "Running database migrations..."
if [ -n "$DATABASE_URL" ]; then
    DATABASE_URL="$DATABASE_URL" go run ./cmd/util migrate
else
    go run ./cmd/util migrate
fi
success "Migrations complete"

# Development users are never seeded automatically. Use the opt-in utility
# with ENVIRONMENT=development and a unique DEV_SEED_PASSWORD on a private DB.

# ---- start server ----
info "Starting application server on port $PORT..."
pkill -f "probably-server" 2>/dev/null || true
sleep 1

# Re-source .env so the server picks up any ngrok URL updates
set -a
source "$REPO_DIR/.env" 2>/dev/null || true
set +a

RUNTIME_MODE=app /tmp/probably-server > /tmp/probably-server.log 2>&1 &
SERVER_PID=$!

# Wait for server to respond
MAX_WAIT=60; WAITED=0
while [ "$WAITED" -lt "$MAX_WAIT" ]; do
    if curl -sf "http://localhost:$PORT" > /dev/null 2>&1; then
        break
    fi
    WAITED=$((WAITED + 1))
    sleep 1
done

if curl -sf "http://localhost:$PORT" > /dev/null 2>&1; then
    success "Server is ready"
else
    warn "Server did not respond within ${MAX_WAIT}s — check /tmp/probably-server.log"
fi

# ---- summary ----
LOCAL_URL="http://localhost:$PORT"
PUBLIC_URL="${NGROK_URL:-$LOCAL_URL}"

echo ""
echo -e "${BOLD}============================================================${NC}"
echo -e "${GREEN}  Probably cloud environment is ready!${NC}"
echo -e "${BOLD}============================================================${NC}"
echo ""
echo -e "  ${BOLD}App URL:${NC}      $PUBLIC_URL"
echo -e "  ${BOLD}Local URL:${NC}    $LOCAL_URL"
echo ""
echo "  Register your own account; no shared development login was created."
echo ""
if [ -n "$NGROK_URL" ]; then
echo -e "  ${BOLD}Webhook URLs:${NC}"
echo -e "    Plaid:    $NGROK_URL/api/plaid/webhook"
echo -e "    Teller:   $NGROK_URL/api/teller/webhook"
echo -e "    Akahu:    $NGROK_URL/api/akahu/webhook"
echo -e "    Stripe:   $NGROK_URL/api/stripe/webhook"
echo ""
echo -e "  ${BOLD}ngrok dashboard:${NC} http://localhost:4040"
fi
echo -e "  ${BOLD}Database:${NC}     ${DATABASE_URL:-<not set>}"
echo -e "  ${BOLD}Server logs:${NC}  /tmp/probably-server.log"
echo -e "  ${BOLD}ngrok logs:${NC}   /tmp/ngrok.log"
echo ""
echo -e "  Server PID: $SERVER_PID"
echo -e "${BOLD}============================================================${NC}"
