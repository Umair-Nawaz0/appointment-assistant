#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ENV_FILE="$PROJECT_DIR/.env"
EXAMPLE_ENV="$PROJECT_DIR/.env.example"
cd "$PROJECT_DIR"

if ! command -v docker >/dev/null 2>&1; then
  echo "Error: Docker is not installed or is not on PATH." >&2
  echo "Install Docker Desktop or Docker Engine, then run bash start.sh again." >&2
  exit 1
fi
if ! docker compose version >/dev/null 2>&1; then
  echo "Error: Docker Compose v2 is required (the 'docker compose' command)." >&2
  exit 1
fi
if ! docker info >/dev/null 2>&1; then
  echo "Error: Docker is installed but the daemon is not running or is not accessible." >&2
  exit 1
fi

random_secret() {
  if command -v openssl >/dev/null 2>&1; then
    openssl rand -hex 32
  elif command -v python3 >/dev/null 2>&1; then
    python3 -c 'import secrets; print(secrets.token_hex(32))'
  else
    echo "Error: openssl or python3 is required to generate local secrets." >&2
    exit 1
  fi
}

set_env_value() {
  local key="$1" value="$2" tmp
  tmp="$(mktemp)"
  awk -v key="$key" -v value="$value" '
    BEGIN { done=0 }
    index($0, key "=") == 1 { print key "=" value; done=1; next }
    { print }
    END { if (!done) print key "=" value }
  ' "$ENV_FILE" > "$tmp"
  mv "$tmp" "$ENV_FILE"
}

ensure_secret() {
  local key="$1" placeholder="$2" current
  current="$(grep -E "^${key}=" "$ENV_FILE" | tail -n 1 | cut -d= -f2- || true)"
  if [ -z "$current" ] || [ "$current" = "$placeholder" ]; then
    set_env_value "$key" "$(random_secret)"
    echo "Generated a local $key in .env (value not printed)."
  fi
}

if [ ! -f "$ENV_FILE" ]; then
  cp "$EXAMPLE_ENV" "$ENV_FILE"
  echo "Created .env from .env.example."
fi
chmod 600 "$ENV_FILE" 2>/dev/null || true
ensure_secret PGPASSWORD CHANGE_ME_DATABASE_PASSWORD
ensure_secret BACKEND_API_KEY CHANGE_ME_BACKEND_API_KEY
ensure_secret N8N_ENCRYPTION_KEY CHANGE_ME_N8N_ENCRYPTION_KEY
mkdir -p data credentials

echo "Building and starting PostgreSQL, FastAPI backend, and n8n..."
docker compose --env-file "$ENV_FILE" up -d --build

backend_port="$(grep -E '^BACKEND_HOST_PORT=' "$ENV_FILE" | tail -n 1 | cut -d= -f2- || true)"
n8n_port="$(grep -E '^N8N_HOST_PORT=' "$ENV_FILE" | tail -n 1 | cut -d= -f2- || true)"
db_port="$(grep -E '^PG_HOST_PORT=' "$ENV_FILE" | tail -n 1 | cut -d= -f2- || true)"
backend_port="${backend_port:-4000}"
n8n_port="${n8n_port:-5678}"
db_port="${db_port:-5433}"

wait_for_url() {
  local name="$1" url="$2" attempts=60
  echo "Waiting for $name at $url ..."
  for _ in $(seq 1 "$attempts"); do
    if curl -fsS "$url" >/dev/null 2>&1; then
      echo "$name is ready."
      return 0
    fi
    sleep 2
  done
  echo "Error: $name did not become ready. Recent logs:" >&2
  docker compose --env-file "$ENV_FILE" ps >&2 || true
  docker compose --env-file "$ENV_FILE" logs --tail=80 backend n8n db db-init >&2 || true
  return 1
}

if ! command -v curl >/dev/null 2>&1; then
  echo "Error: curl is required for readiness checks." >&2
  exit 1
fi
wait_for_url "FastAPI backend" "http://127.0.0.1:${backend_port}/api/health"
wait_for_url "n8n" "http://127.0.0.1:${n8n_port}/healthz"

cat <<EOF

Appointment Assistant is running.

  API root:       http://localhost:${backend_port}/
  API docs:       http://localhost:${backend_port}/docs
  Health check:   http://localhost:${backend_port}/api/health
  n8n:            http://localhost:${n8n_port}
  PostgreSQL:     localhost:${db_port} (database/user are in .env)

Demo business login for API testing:
  Email:          owner@example.com
  Password:       Password123!

Optional provider setup:
  - Add GEMINI_API_KEY to .env to enable the Gemini agent.
  - Add GMAIL_SENDER_EMAIL + GMAIL_APP_PASSWORD and set MAIL_MODE=smtp
    to send real email. Without them, email is logged in console mode.
  - The n8n email workflow also needs a Gmail OAuth2 credential selected
    in n8n before it can send through the Gmail node.

Useful commands:
  Logs:           docker compose logs -f
  Stop:           bash stop.sh
  Stop + volumes: bash stop.sh --volumes   (deletes local DB/n8n data)
EOF
