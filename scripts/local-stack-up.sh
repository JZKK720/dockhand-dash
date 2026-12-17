#!/usr/bin/env bash
# Bring up the local Dockhand stack (app + Postgres with pgvector).
#
# Usage: scripts/local-stack-up.sh [--pull]
#
# --pull first refreshes the digest-pinned images.

set -euo pipefail

cd "$(dirname "$0")/.."

COMPOSE_FILE="docker-compose.local.yaml"

if [ "$#" -gt 1 ] || { [ "$#" -eq 1 ] && [ "$1" != "--pull" ]; }; then
	echo "Usage: scripts/local-stack-up.sh [--pull]" >&2
	echo "Unknown argument: ${1:-}" >&2
	exit 2
fi

command -v docker >/dev/null 2>&1 || {
	echo "!! Docker is required." >&2
	exit 1
}

docker compose version >/dev/null 2>&1 || {
	echo "!! Docker Compose is required." >&2
	exit 1
}

docker compose -f "$COMPOSE_FILE" config -q

if [ "${1:-}" = "--pull" ]; then
	echo "==> Pulling pinned images"
	docker compose -f "$COMPOSE_FILE" pull
fi

echo "==> Starting Postgres (pgvector) and Dockhand"
if ! docker compose -f "$COMPOSE_FILE" up -d --wait --wait-timeout 180; then
	echo "!! The stack did not become healthy. Recent status and logs:" >&2
	docker compose -f "$COMPOSE_FILE" ps -a >&2 || true
	docker compose -f "$COMPOSE_FILE" logs --tail 100 >&2 || true
	exit 1
fi

bash scripts/local-stack-e2e.sh

echo "==> Dockhand is up: http://127.0.0.1:4131"