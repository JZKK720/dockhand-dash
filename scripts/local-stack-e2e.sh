#!/usr/bin/env bash
# Verify the local Dockhand stack end to end.

set -euo pipefail

cd "$(dirname "$0")/.."

COMPOSE_FILE="docker-compose.local.yaml"

if ! command -v docker >/dev/null 2>&1; then
	echo "!! Docker is required to verify the local stack." >&2
	exit 1
fi

if ! docker compose version >/dev/null 2>&1; then
	echo "!! Docker Compose is required to verify the local stack." >&2
	exit 1
fi

fail() {
	echo "!! $1" >&2
	docker compose -f "$COMPOSE_FILE" ps -a >&2 || true
	docker compose -f "$COMPOSE_FILE" logs --tail 100 >&2 || true
	exit 1
}

docker compose -f "$COMPOSE_FILE" config -q \
	|| fail "The local Compose configuration is invalid."

postgres_id="$(docker compose -f "$COMPOSE_FILE" ps -q postgres)"
[ -n "$postgres_id" ] || fail "The postgres service is not running."
postgres_health="$(docker inspect -f '{{.State.Health.Status}}' "$postgres_id")"
[ "$postgres_health" = "healthy" ] \
	|| fail "The postgres service is not healthy (status: $postgres_health)."

init_id="$(docker compose -f "$COMPOSE_FILE" ps -a -q pgvector-init)"
[ -n "$init_id" ] || fail "The pgvector-init service did not run."
init_exit="$(docker inspect -f '{{.State.ExitCode}}' "$init_id")"
[ "$init_exit" = "0" ] \
	|| fail "The pgvector-init service exited with code $init_exit."

vector_version="$(
	docker compose -f "$COMPOSE_FILE" exec -T postgres \
		psql -U dockhand -d dockhand -Atqc \
		"SELECT extversion FROM pg_extension WHERE extname = 'vector';"
)"
[ -n "$vector_version" ] \
	|| fail "The vector extension is missing from the dockhand database."

distance="$(
	docker compose -f "$COMPOSE_FILE" exec -T postgres \
		psql -U dockhand -d dockhand -Atqc \
		"SELECT '[1,2]'::vector <-> '[1,2]'::vector;"
)"
[ "$distance" = "0" ] \
	|| fail "pgvector returned distance $distance for identical vectors instead of 0."

docker compose -f "$COMPOSE_FILE" exec -T dockhand node -e \
	"(async () => { \
		const response = await fetch('http://127.0.0.1:3000/api/health/database'); \
		const health = await response.json(); \
		if (!response.ok || health.healthy !== true || health.database !== 'postgresql' || health.pendingMigrations !== 0) { \
			console.error(JSON.stringify(health)); \
			process.exit(1); \
		} \
	})().catch(error => { console.error(error); process.exit(1); })" \
	|| fail "Dockhand database health is not a fully migrated PostgreSQL stack."

docker_version="$(
	docker compose -f "$COMPOSE_FILE" exec -T dockhand \
		docker info --format '{{.ServerVersion}}'
)"
[ -n "$docker_version" ] \
	|| fail "Dockhand cannot reach the mounted Docker socket."

echo "==> E2E passed"
echo "==> pgvector: $vector_version"
echo "==> vector distance: $distance"
echo "==> database: PostgreSQL, 0 pending migrations"
echo "==> Docker socket server: $docker_version"
