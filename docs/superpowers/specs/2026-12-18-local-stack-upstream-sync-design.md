# Local Full-Stack Upstream Sync Design

## Intent

Bring the Dockhand fork on this Windows machine up to the current upstream
`Finsys/dockhand` source without rewriting local history, and run the complete
Dockhand + PostgreSQL/pgvector stack from Docker Compose using reproducible
image references. The outcome must be verifiable end to end: the app is
healthy, migrations use PostgreSQL, pgvector is installed, a vector distance
query succeeds, and Dockhand can reach the host Docker engine through its
mounted socket.

## Goals

- Merge upstream `main` into local `main` while preserving the fork's six local
  commits.
- Pin the Dockhand release and pgvector image by immutable multi-platform
  digests.
- Make Compose wait for PostgreSQL readiness and ensure the `vector` extension
  is installed before Dockhand starts.
- Provide one repeatable command that starts the stack and verifies the real
  runtime end to end.
- Keep upstream-owned compose files unchanged so future upstream merges remain
  straightforward.
- Document both the update procedure and the current GHCR limitation.

## Non-goals

- No semantic-search product feature, embedding generation, schema change, or
  AI provider integration is added. This task proves the pgvector runtime
  substrate only.
- No Docker image is built locally.
- No force-push, rebase, or rewrite of `main`.
- No unrelated upstream test or platform fixes.
- No replication of the upstream Docker Hub image into GHCR. Upstream currently
  has no reachable public GHCR Dockhand package, and a GHCR publishing pipeline
  cannot be made runnable locally without repository credentials.

## Anti-goals

- A compose file that tracks mutable `latest` tags and calls that "pinned."
- Declaring success after containers start without checking PostgreSQL,
  pgvector, app health, migrations, and Docker socket access.
- Silently replacing the local fork's upstream customizations.
- Leaving a half-started stack or ambiguous health failure without diagnostics.

## Constraints and verified state

- The repository is a fork of `Finsys/dockhand`.
- Local `main` is at `48da0ea`, six commits ahead and 109 commits behind
  upstream `main` at `3f27e891`. Git's three-way merge calculation reports no
  textual conflicts.
- The latest upstream release is `v1.0.61`.
- The verified multi-platform Dockhand digest is
  `fnsys/dockhand:v1.0.61@sha256:c6ea8aaa6e07625af5eedc4ccabd69527ae7e76e13c6afe25e38c4819cd96f80`.
- The verified pgvector digest is
  `pgvector/pgvector:pg16@sha256:e6d8e5e37ceb25639628e11ca011b90ff6f2b7beb9c2698b2575f3b0038a4c30`.
- Current Docker Desktop supports the checked multi-platform images.
- Upstream publishes Dockhand to Docker Hub. The expected
  `ghcr.io/fnsys/dockhand` and `ghcr.io/finsys/dockhand` namespaces do not
  expose a pullable public package.
- The app image includes Docker CLI/Compose and runs with Docker socket GID
  adaptation in its entrypoint.
- `docs/superpowers/plans/2026-11-15-local-docker-pgvector-runtime.md` describes
  a much broader semantic-search feature. It is superseded for this task by
  this narrower runtime-only design; that plan's product-code tasks are not
  implemented.

## Approaches considered

### A. Merge upstream and pin official public images by digest

Merge upstream `main` without rebasing, retain the existing local-only compose
file, pin upstream's Docker Hub release and the official pgvector image to
their verified digests, and add runtime initialization plus an E2E verifier.

Tradeoff: the image source remains Docker Hub, not GHCR. This approach is the
only option that can be started and verified on this machine immediately
without a new publication system.

### B. Publish the merged source to the fork's GHCR

Add a GitHub Actions workflow that builds a `ghcr.io/jzkk720/...` app image,
publish it, resolve the resulting digest, and pin Compose to it. The pgvector
image would still be pulled from Docker Hub unless it were mirrored too.

Tradeoff: the stack becomes dependent on a fork-owned supply chain and GitHub
credentials. The first local run cannot use the selected digest until CI has
published it, and this changes image ownership rather than merely syncing
upstream.

### C. Mirror both images to GHCR

Copy both upstream Dockhand and pgvector image contents into the fork's GHCR
namespace, then pin both mirrored digests.

Tradeoff: fully satisfies an all-GHCR source policy, but creates a larger
maintenance and provenance obligation, duplicates third-party artifacts, and
requires authenticated registry publication. It adds the most operational risk
without improving this local runtime.

**Chosen: A.** It best matches "sync and pin to upstream" and produces a
working machine-local stack now. The implementation will state plainly that
GHCR is unavailable as an upstream source and will not silently substitute an
unverified package.

## Implementation design

### 1. Upstream merge

1. Add `upstream` pointing at `https://github.com/Finsys/dockhand.git` if
   absent.
2. Fetch upstream `main`.
3. Create a normal merge commit into local `main`; do not rebase or force-push.
4. Resolve only genuine conflicts and preserve:
   - `.gitattributes`
   - `.gitignore`
   - `docker-compose.local.yaml`
   - local stack scripts
   - local stack documentation
5. Run the repository's smallest relevant checks after the merge.

### 2. Compose topology

Only `docker-compose.local.yaml` is changed.

- `postgres`
  - pinned pgvector image by digest
  - development credentials supplied explicitly
  - named data volume
  - loopback-only host port
  - `pg_isready` healthcheck
- `pgvector-init`
  - uses the exact same pinned image digest
  - depends on healthy `postgres`
  - runs `CREATE EXTENSION IF NOT EXISTS vector`
  - verifies vector creation and exits successfully
- `dockhand`
  - pinned `fnsys/dockhand:v1.0.61` image by digest
  - depends on healthy `postgres` and successful `pgvector-init`
  - loopback-only host port `4131`
  - named app data volume
  - mounted `/var/run/docker.sock`
  - app/database healthcheck using its Node runtime

Using a one-shot initialization service is intentional. Merely selecting the
pgvector image does not create the `vector` extension in an existing database,
and an entrypoint init script runs only for a fresh data volume.

### 3. Operational scripts

- Extend `scripts/local-stack-up.sh` to:
  - validate Docker and Compose availability
  - optionally pull pinned images
  - bring up the full dependency graph
  - wait with bounded timeouts
  - fail with compose logs and status on timeout
  - invoke the E2E verifier
- Keep `scripts/local-stack-down.sh` focused on teardown and validate accepted
  arguments.
- Add `scripts/local-stack-e2e.sh` as the repeatable runtime assertion:
  1. parse and validate Compose
  2. wait for healthy/running services
  3. query `pg_extension` for `vector`
  4. execute a real pgvector cast and distance expression
  5. call `/api/health/database` and assert a healthy PostgreSQL response with
     no pending migrations
  6. verify Dockhand can execute `docker info` through the mounted socket

The scripts will remain Bash-compatible for the Git Bash tooling already
present on this repository's Windows environment.

### 4. Documentation

Update `docs/local-stack.md` to show:

- exact pinned image tags and digests
- the fact that images come from Docker Hub, not GHCR
- current sync/merge/update procedure
- start, E2E, stop, and data-removal commands
- extension and socket verification performed by the E2E script
- localhost-only security behavior
- how to replace defaults with a future verified GHCR digest after publication

## Validation

1. `docker compose -f docker-compose.local.yaml config -q`
2. Focused unit tests for script/compose contracts, if added.
3. `bash scripts/local-stack-up.sh --pull`
4. `bash scripts/local-stack-e2e.sh`
5. `docker compose -f docker-compose.local.yaml ps`
6. `npm run check` or the smallest equivalent upstream-supported type check.
7. Confirm `git status` contains only intentional changes and the upstream
   merge commit/history is preserved.

Validation is complete only when the E2E script succeeds against containers on
this machine; container creation alone is not sufficient.

## Risks and mitigations

- **Upstream merge changes behavior or migrations.** Pin the released image and
  run the database health endpoint plus E2E after the merge.
- **An existing volume predates pgvector setup.** The `pgvector-init` service
  runs idempotently on every start instead of relying on initial database
  provisioning.
- **The app starts before the database is usable.** Compose uses health
  conditions and a completed initialization dependency.
- **The socket is mounted but unusable by the app user.** E2E executes
  `docker info` inside the Dockhand container and fails if access is denied.
- **Mutable tags drift.** Every image reference includes a digest. Future
  updates require explicitly changing tag and digest together.
- **GHCR is expected.** Documentation records that no verified upstream GHCR
  image currently exists; no private, nonexistent, or unverified package is
  used as a placeholder.

## Builder decisions

- No semantic-search API or vector-backed application schema is in scope.
- Docker Hub is the pragmatic image source for the runnable stack.
- Compose is the single runtime definition; shell scripts only orchestrate and
  verify it.
- The loopback bindings, named volumes, and development credentials from the
  existing local stack remain local-development defaults.

## Left to the builder

Minor command syntax, test-file organization, error text, and exact waiting
intervals may be chosen to match repository conventions, provided every
validation assertion in this document remains explicit and fail-fast.
