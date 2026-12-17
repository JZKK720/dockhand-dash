#!/usr/bin/env bash
# Stop the local Dockhand stack.
#
# Usage: scripts/local-stack-down.sh [--volumes]
#
# --volumes also deletes the Postgres and app data volumes.

set -euo pipefail

cd "$(dirname "$0")/.."

if [ "$#" -gt 1 ] || { [ "$#" -eq 1 ] && [ "$1" != "--volumes" ]; }; then
	echo "Usage: scripts/local-stack-down.sh [--volumes]" >&2
	echo "Unknown argument: ${1:-}" >&2
	exit 2
fi

if [ "${1:-}" = "--volumes" ]; then
	docker compose -f docker-compose.local.yaml down --volumes
else
	docker compose -f docker-compose.local.yaml down
fi