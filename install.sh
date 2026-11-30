#!/bin/sh
# Optional source installer. See README.md for Docker and manual setup.
set -eu

INSTALL_DIR="${PROBABLY_INSTALL_DIR:-$HOME/.probably}"
BIN_DIR="${PROBABLY_BIN_DIR:-$HOME/.local/bin}"
REPOSITORY=https://github.com/asomervell/probably.git

for tool in git go openssl; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        echo "$tool is required. See the repository README and go.mod for prerequisites." >&2
        exit 1
    fi
done

if [ -e "$INSTALL_DIR" ]; then
    if [ ! -d "$INSTALL_DIR/.git" ]; then
        echo "Refusing to overwrite an existing non-repository directory: $INSTALL_DIR" >&2
        exit 1
    fi
    origin=$(git -C "$INSTALL_DIR" remote get-url origin)
    case "$origin" in
        https://github.com/asomervell/probably|https://github.com/asomervell/probably.git) ;;
        *) echo "Existing checkout has a different origin; leaving it unchanged." >&2; exit 1 ;;
    esac
    if [ -n "$(git -C "$INSTALL_DIR" status --porcelain)" ]; then
        echo "Existing checkout has local changes; leaving it unchanged." >&2
        exit 1
    fi
    git -C "$INSTALL_DIR" fetch origin main
    git -C "$INSTALL_DIR" merge --ff-only FETCH_HEAD
else
    git clone --depth 1 "$REPOSITORY" "$INSTALL_DIR"
fi

cd "$INSTALL_DIR"
go build -o probably-server ./cmd/server
sh scripts/setup-env.sh

mkdir -p "$BIN_DIR"
launcher="$BIN_DIR/probably"
if [ -L "$launcher" ]; then
    if [ "$(readlink "$launcher")" != "$INSTALL_DIR/probably-server" ]; then
        echo "Refusing to replace an unrelated launcher: $launcher" >&2
        exit 1
    fi
elif [ -e "$launcher" ] && ! grep -q '^# Probably launcher$' "$launcher"; then
    echo "Refusing to replace an unrelated executable: $launcher" >&2
    exit 1
fi

# Quote the checkout path as shell data, including spaces and single quotes.
quoted_dir=$(printf '%s' "$INSTALL_DIR" | sed "s/'/'\\\\''/g")
tmp_launcher=$(mktemp "$BIN_DIR/.probably-launcher.XXXXXX")
trap 'rm -f "$tmp_launcher"' EXIT HUP INT TERM
printf '#!/bin/sh\n# Probably launcher\ncd '\''%s'\'' || exit 1\nexec ./probably-server "$@"\n' "$quoted_dir" > "$tmp_launcher"
chmod 755 "$tmp_launcher"
mv -f "$tmp_launcher" "$launcher"

echo "Installed the server and local configuration in $INSTALL_DIR"
echo "Start PostgreSQL separately: cd '$INSTALL_DIR' && docker compose up --build -d db"
echo "Then run: $launcher"
echo "The launcher loads configuration and static assets from the checkout."
echo "Financial records are stored in PostgreSQL; back up its volume and your .env."
case ":$PATH:" in
    *":$BIN_DIR:"*) ;;
    *) echo "Add $BIN_DIR to your PATH to run 'probably' by name." ;;
esac
