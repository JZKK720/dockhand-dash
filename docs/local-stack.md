# Running Dockhand locally (Docker + pgvector)

Run Dockhand and PostgreSQL with pgvector as a complete, local Docker stack.
Nothing is built from the Windows checkout, which avoids host line-ending
problems for container entrypoints.

## Pinned images

| Service | Image | Source | Loopback port |
| --- | --- | --- | --- |
| Dockhand | `fnsys/dockhand:v1.0.61@sha256:c6ea8aaa6e07625af5eedc4ccabd69527ae7e76e13c6afe25e38c4819cd96f80` | Docker Hub, upstream release | `127.0.0.1:4131` |
| PostgreSQL + pgvector | `pgvector/pgvector:pg16@sha256:e6d8e5e37ceb25639628e11ca011b90ff6f2b7beb9c2698b2575f3b0038a4c30` | Docker Hub, official pgvector image | `127.0.0.1:5432` |

Both images have tags for readability and immutable digests for reproducibility.
The one-shot `pgvector-init` service uses the same PostgreSQL image and runs
`CREATE EXTENSION IF NOT EXISTS vector` on every startup, so an existing database
volume is safe to reuse.

Dockhand is not currently available from a verified public upstream GHCR
package. The expected `ghcr.io/fnsys/dockhand` and
`ghcr.io/finsys/dockhand` namespaces do not expose a pullable image, so this
local stack deliberately uses upstream's supported Docker Hub publication.
If a GHCR image is published later, replace the tag and digest in
`docker-compose.local.yaml` together and verify its manifest before use.

## Prerequisites

- Docker Desktop running with Linux containers.
- Git Bash or another Bash shell for the helper scripts.

The app mounts `/var/run/docker.sock`, allowing Dockhand to manage the same
Docker engine. The E2E script verifies that this is actually usable by the app
container rather than assuming the mount is sufficient.

## Start and verify

```bash
# Use the configured digest-pinned images (pulls them if they are absent).
bash scripts/local-stack-up.sh

# Refresh the pinned registry manifests before startup.
bash scripts/local-stack-up.sh --pull
```

Startup waits for:

1. healthy PostgreSQL
2. successful completion of `pgvector-init`
3. healthy Dockhand

It then runs the runtime E2E verifier. A successful start prints:

- UI: <http://127.0.0.1:4131>
- pgvector extension version and successful vector-distance query
- PostgreSQL database health with zero pending migrations
- the Docker engine server version visible through the mounted socket

Run the verifier again independently:

```bash
bash scripts/local-stack-e2e.sh
```

## Stop

```bash
# Stop containers and keep named volumes.
bash scripts/local-stack-down.sh

# Stop and delete the PostgreSQL and Dockhand data volumes.
bash scripts/local-stack-down.sh --volumes
```

Or inspect and drive the Compose project directly:

```bash
docker compose -f docker-compose.local.yaml config
docker compose -f docker-compose.local.yaml ps
docker compose -f docker-compose.local.yaml logs
docker compose -f docker-compose.local.yaml pull
docker compose -f docker-compose.local.yaml up -d --wait
docker compose -f docker-compose.local.yaml down
```

## About pgvector

`pgvector/pgvector:pg16` includes PostgreSQL 16 and the `vector` extension.
The local stack proves that the extension is installed and that vector distance
operators work, but the stock upstream application does not yet create
application vector columns or provide semantic search. Those are intentionally
outside this runtime setup.

## Updating the upstream source and images

Keep source synchronization and image pinning separate and explicit:

```bash
git fetch upstream main
git merge --no-ff FETCH_HEAD
```

Do not rebase or force-push the fork's `main` branch. To select a newer Dockhand
release, resolve its multi-platform manifest digest first, then update both the
release tag and digest in `docker-compose.local.yaml`:

```bash
docker buildx imagetools inspect fnsys/dockhand:<release>
docker compose -f docker-compose.local.yaml pull
bash scripts/local-stack-up.sh
```

Use the same process for a newer pgvector tag. Never leave a mutable tag as the
only image identifier.

## Security

Both published ports bind to `127.0.0.1`, so other machines cannot reach the
stack through these mappings. The development database still uses
`changeme`; change `POSTGRES_PASSWORD` and `DATABASE_URL` together before using
this Compose file beyond an isolated local workstation.

Dockhand may start with authentication disabled and log a warning. Enable
authentication in **Settings -> Authentication** when the instance needs an
additional access boundary.
