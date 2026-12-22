#!/usr/bin/env bash
set -euo pipefail
PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$PROJECT_DIR"
if [ "${1:-}" = "--volumes" ]; then
  docker compose down --volumes
else
  docker compose down "$@"
fi
