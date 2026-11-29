#!/usr/bin/env bash
# One-time local setup for Settle Up on macOS (Apple Silicon or Intel).
# Safe to re-run: every step checks before installing.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
REQUIRED_NODE_MAJOR=20

say()  { printf "\n\033[1;36m▶ %s\033[0m\n" "$*"; }
ok()   { printf "  \033[32m✓ %s\033[0m\n" "$*"; }
warn() { printf "  \033[33m! %s\033[0m\n" "$*"; }

# ---------- Homebrew ----------
say "Homebrew"
if ! command -v brew >/dev/null 2>&1; then
  warn "Homebrew not found – installing"
  /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
  eval "$(/opt/homebrew/bin/brew shellenv 2>/dev/null || /usr/local/bin/brew shellenv)"
fi
BREW_V="$(brew --version 2>/dev/null)"; ok "${BREW_V%%$'\n'*}"

# ---------- Node (via nvm, which you already have in ~/.nvm) ----------
say "Node.js (>= ${REQUIRED_NODE_MAJOR})"
export NVM_DIR="$HOME/.nvm"
if [ -s "$NVM_DIR/nvm.sh" ]; then
  # shellcheck disable=SC1091
  . "$NVM_DIR/nvm.sh"
else
  warn "nvm not found – installing via brew"
  brew install nvm
  mkdir -p "$NVM_DIR"
  # shellcheck disable=SC1091
  . "$(brew --prefix nvm)/nvm.sh"
fi
CURRENT_MAJOR=$(node -v 2>/dev/null | sed -E 's/^v([0-9]+).*/\1/' || echo 0)
if [ "${CURRENT_MAJOR:-0}" -lt "$REQUIRED_NODE_MAJOR" ]; then
  warn "Node $(node -v 2>/dev/null || echo 'missing') is too old – installing LTS"
  nvm install --lts
  nvm alias default 'lts/*'
fi
nvm use default >/dev/null 2>&1 || true
ok "node $(node -v), npm $(npm -v)"

# ---------- Docker CLI + Colima ----------
say "Docker (Colima runtime)"
command -v colima >/dev/null 2>&1 || brew install colima
command -v docker >/dev/null 2>&1 || brew install docker
if ! docker compose version >/dev/null 2>&1; then
  brew install docker-compose
  mkdir -p "$HOME/.docker/cli-plugins"
  ln -sfn "$(brew --prefix)/opt/docker-compose/bin/docker-compose" "$HOME/.docker/cli-plugins/docker-compose"
fi
if ! colima status >/dev/null 2>&1; then
  warn "Starting Colima (2 CPU / 4 GB)…"
  colima start --cpu 2 --memory 4
fi
ok "$(docker --version)"
ok "$(docker compose version)"

# ---------- Flutter ----------
say "Flutter"
if command -v flutter >/dev/null 2>&1; then
  FLUTTER_V="$(flutter --version 2>&1 || true)"
  ok "${FLUTTER_V%%$'\n'*}"
else
  warn "flutter not on PATH – install it or add it to PATH, then re-run"
fi

# ---------- Database ----------
say "Starting Postgres"
cd "$ROOT"
PG_PORT="${PG_PORT:-5433}"
if lsof -nP -iTCP:"$PG_PORT" -sTCP:LISTEN >/dev/null 2>&1 && [ -z "$(docker ps -q --filter 'name=^settleup-postgres$')" ]; then
  warn "Port $PG_PORT is already in use by:"
  lsof -nP -iTCP:"$PG_PORT" -sTCP:LISTEN | sed 's/^/    /'
  warn "Re-run with another port, e.g.:  PG_PORT=5434 bash scripts/setup-mac.sh"
  exit 1
fi
docker compose rm -sf postgres >/dev/null 2>&1 || true   # clear a half-created container from a failed run
PG_PORT="$PG_PORT" docker compose up -d postgres
printf "  waiting for postgres"
until docker exec settleup-postgres pg_isready -U settleup -d settleup >/dev/null 2>&1; do printf "."; sleep 1; done
echo; ok "postgres ready on localhost:$PG_PORT"

# ---------- Backend ----------
say "Backend dependencies, migrations, seed"
cd "$ROOT/backend"
[ -f .env ] || cp .env.example .env
# keep DATABASE_URL in sync with the chosen host port
sed -i '' -E "s#@localhost:[0-9]+/settleup#@localhost:${PG_PORT}/settleup#" .env
npm install
npm run db:migrate
npm run db:seed
ok "backend ready – run: cd backend && npm run dev"

# ---------- App ----------
if command -v flutter >/dev/null 2>&1; then
  say "Flutter platforms + packages"
  cd "$ROOT/app"
  bash tool/setup_platforms.sh
  ok "app ready – run: cd app && flutter run -d chrome"
fi

say "Done. See README.md for run commands."
