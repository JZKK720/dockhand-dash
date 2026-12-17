# Upstream Sync and Pinned pgvector Stack Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Merge current upstream and run a digest-pinned Dockhand + pgvector stack on this Windows machine with repeatable E2E verification.

**Architecture:** Preserve local fork commits with a normal merge, keep the runtime definition in `docker-compose.local.yaml`, and use shell scripts for orchestration and fail-fast assertions. The app and pgvector images remain on their verified public Docker Hub sources because no public upstream GHCR Dockhand package exists.

**Tech Stack:** Git, Docker Compose v5, PostgreSQL 16, pgvector, Bash, Node 24 image runtime.

**Spec:** `docs/superpowers/specs/2026-12-18-local-stack-upstream-sync-design.md`

## Global Constraints

- Merge upstream `main` at `3f27e891` without rebase or force-push; preserve the six local commits.
- Pin `fnsys/dockhand:v1.0.61` with digest `sha256:c6ea8aaa6e07625af5eedc4ccabd69527ae7e76e13c6afe25e38c4819cd96f80`.
- Pin `pgvector/pgvector:pg16` with digest `sha256:e6d8e5e37ceb25639628e11ca011b90ff6f2b7beb9c2698b2575f3b0038a4c30`.
- Do not modify upstream-owned `docker-compose.yaml` or `docker-compose-postgresql.yaml`.
- Do not add semantic-search product code or migrations.
- Bind host ports to loopback only.
- The one-shot pgvector initializer must be idempotent and must complete before Dockhand starts.
- Verification must exercise PostgreSQL health, the `vector` extension, a real vector expression, app migrations, and Docker socket access.

## Review Focus

1. Existing PostgreSQL volumes may predate extension creation; initialization must run on every start, not only first volume creation.
2. A healthy container may still lack migrations or pgvector; E2E must inspect the database and extension, not only process state.
3. PostgreSQL can be ready while Dockhand cannot reach it; E2E must assert the app's database health endpoint reports PostgreSQL.
4. A socket mount can exist while the non-root app user cannot use it; E2E must run Docker CLI inside Dockhand.
5. Image tags may move after planning; compose references must include digests and tests must reject mutable-only references.

---

### Task 1: Merge upstream main

**Files:**
- Modify as resolved by Git: upstream files
- Preserve: `.gitattributes`, `.gitignore`, `docker-compose.local.yaml`,
  `docs/local-stack.md`, `scripts/local-stack-up.sh`,
  `scripts/local-stack-down.sh`,
  `docs/superpowers/specs/2026-12-18-local-stack-upstream-sync-design.md`,
  `docs/superpowers/plans/2026-12-18-upstream-pinned-pgvector-stack.md`

**Interfaces:**
- Consumes: upstream `Finsys/dockhand` `main` at `3f27e891`.
- Produces: current local `main` containing upstream commits plus all local files
  in a normal merge commit.

- [ ] **Step 1: Inspect status and confirm no uncommitted unrelated work**

Run: `git status --short --branch`
Expected: only this task's new design and plan files before they are committed.

- [ ] **Step 2: Commit the design and plan**

Run:

```bash
git add docs/superpowers/specs/2026-12-18-local-stack-upstream-sync-design.md docs/superpowers/plans/2026-12-18-upstream-pinned-pgvector-stack.md
git commit -m "docs: plan upstream and local stack sync"
```

Expected: a commit containing only the spec and plan.

- [ ] **Step 3: Configure and fetch upstream**

Ensure `upstream` points at `https://github.com/Finsys/dockhand.git`, then fetch
`main`.

Expected: `FETCH_HEAD` equals `3f27e891` unless upstream advances before
execution; record the actual merged SHA.

- [ ] **Step 4: Merge upstream main**

Run: `git merge --no-ff FETCH_HEAD`
Expected: normal merge commit with no rebase or force-push.

- [ ] **Step 5: Resolve only genuine conflicts**

Keep upstream changes by default and reapply local-only files where they are
absent or overwritten. If a tracked upstream file conflicts with a local
modification, preserve both intents and document the resolution in the merge
commit.

- [ ] **Step 6: Verify ancestry**

Run: `git merge-base --is-ancestor FETCH_HEAD HEAD`
Expected: exit code 0.

- [ ] **Step 7: Record updated upstream SHA in the design and plan**

Update stale exact SHA references if upstream advanced during execution, while
retaining the immutable image release digests selected by the spec.

### Task 2: Pin and harden Compose

**Files:**
- Modify: `docker-compose.local.yaml`
- Test: `tests/local-stack-compose.test.ts`

**Interfaces:**
- Consumes: immutable Dockhand and pgvector digests from the spec.
- Produces: services `postgres`, `pgvector-init`, and `dockhand` with complete
  health/completion dependencies.

- [ ] **Step 1: Write the failing Compose contract test**

Create `tests/local-stack-compose.test.ts` using `Bun.file` and assertions that:

- both `@sha256:` digest strings appear
- neither service image ends at mutable `latest` or `pg16`
- `pgvector-init` runs `CREATE EXTENSION IF NOT EXISTS vector`
- Dockhand depends on `pgvector-init` with `service_completed_successfully`
- both host port mappings begin with `127.0.0.1:`
- Dockhand mounts `/var/run/docker.sock:/var/run/docker.sock`

- [ ] **Step 2: Run the test and verify failure**

Run: `bun test tests/local-stack-compose.test.ts`
Expected: FAIL against the current mutable-tag compose file.

- [ ] **Step 3: Implement pinned Compose topology**

Change `docker-compose.local.yaml` to add the `pgvector-init` one-shot service,
digest-pinned images, localhost port mappings, healthchecks, and dependency
conditions.

The initializer must connect through the `postgres` service and run:

```sql
CREATE EXTENSION IF NOT EXISTS vector;
SELECT 1 / (('[1,2]'::vector <-> '[1,2]'::vector) + 1);
```

- [ ] **Step 4: Validate Compose**

Run: `docker compose -f docker-compose.local.yaml config -q`
Expected: no output and exit code 0.

- [ ] **Step 5: Run the Compose contract test**

Run: `bun test tests/local-stack-compose.test.ts`
Expected: PASS.

### Task 3: Add operational E2E verification

**Files:**
- Modify: `scripts/local-stack-up.sh`
- Modify: `scripts/local-stack-down.sh`
- Create: `scripts/local-stack-e2e.sh`
- Test: `tests/local-stack-scripts.test.ts`

**Interfaces:**
- Consumes: Compose project and the service names from `docker-compose.local.yaml`.
- Produces: `bash scripts/local-stack-up.sh [--pull]` as one-command startup
  plus E2E success, and `bash scripts/local-stack-e2e.sh` as independent
  verification.

- [ ] **Step 1: Write the failing script contract test**

Create `tests/local-stack-scripts.test.ts` using `Bun.file` to assert:

- the E2E script checks `pg_extension`
- it executes a vector distance expression
- it checks `/api/health/database`
- it runs `docker info` inside the Dockhand service
- the up script validates arguments and invokes the E2E script
- the down script rejects unsupported arguments

- [ ] **Step 2: Run the test and verify failure**

Run: `bun test tests/local-stack-scripts.test.ts`
Expected: FAIL because the E2E script does not exist and current scripts lack
argument and runtime assertions.

- [ ] **Step 3: Implement `scripts/local-stack-e2e.sh`**

The script must:

- fail on missing Docker/Compose or a stopped project
- verify `postgres` is healthy
- verify `pgvector-init` exited with code `0`
- query `pg_extension` for `vector`
- run a vector distance expression and require a numeric result
- fetch `/api/health/database`, parse it without adding a dependency, and
  require `healthy=true`, `database=postgres`, and `pendingMigrations=0`
- run `docker info --format '{{.ServerVersion}}'` inside Dockhand
- print concise success output or dump `docker compose ps` and logs before
  failing

- [ ] **Step 4: Harden the up/down scripts**

Update `local-stack-up.sh` to accept only no argument or `--pull`, run Compose
pull when requested, start with `--wait`, and call the E2E script. Update
`local-stack-down.sh` to accept only no argument or `--volumes`.

- [ ] **Step 5: Validate shell syntax**

Run:

```bash
bash -n scripts/local-stack-up.sh scripts/local-stack-down.sh scripts/local-stack-e2e.sh
```

Expected: no output and exit code 0.

- [ ] **Step 6: Run script contract tests**

Run: `bun test tests/local-stack-scripts.test.ts`
Expected: PASS.

### Task 4: Document the reproducible stack

**Files:**
- Modify: `docs/local-stack.md`
- Modify: `docker-compose.local.yaml` comments

**Interfaces:**
- Consumes: final Compose services, scripts, and image digests.
- Produces: accurate local operation and update documentation.

- [ ] **Step 1: Replace mutable/stale instructions**

Document exact `v1.0.61@sha256:...` and `pg16@sha256:...` references, the
upstream Docker Hub source, why GHCR is not used, the normal upstream merge
workflow, and the extension/health/socket checks performed by E2E.

- [ ] **Step 2: Verify no `latest` claim remains**

Run:

```bash
rg "latest|pin|GHCR|ghcr|E2E|e2e" docs/local-stack.md docker-compose.local.yaml scripts/local-stack-*.sh
```

Expected: no mutable image reference and no statement that `latest` is pinned.

### Task 5: Run the full stack and validate

**Files:**
- Test: runtime services and database

**Interfaces:**
- Consumes: merged repository, pinned Compose topology, and operational scripts.
- Produces: a healthy running stack on `127.0.0.1:4131` and a passing E2E run.

- [ ] **Step 1: Pull pinned images**

Run: `docker compose -f docker-compose.local.yaml pull`
Expected: exact digest-pinned images pulled; no mutable `latest` pull.

- [ ] **Step 2: Start and verify once**

Run: `bash scripts/local-stack-up.sh --pull`
Expected: success output from the E2E script and Dockhand URL.

- [ ] **Step 3: Run E2E independently**

Run: `bash scripts/local-stack-e2e.sh`
Expected: PASS for pgvector extension, vector query, PostgreSQL app health,
migration count, and Docker socket.

- [ ] **Step 4: Inspect runtime**

Run: `docker compose -f docker-compose.local.yaml ps`
Expected: Dockhand and Postgres healthy/running; initializer exited 0.

- [ ] **Step 5: Run focused repository checks**

Run:

```bash
bun test tests/local-stack-compose.test.ts tests/local-stack-scripts.test.ts
npm run check
```

Expected: focused tests pass and no new type-check errors.

- [ ] **Step 6: Commit final runtime changes**

Commit the Compose, scripts, tests, and documentation together with a
Conventional Commit message and the required `Co-authored-by` trailer.

- [ ] **Step 7: Final repository verification**

Run:

```bash
git status --short --branch
git --no-pager log --oneline --decorate -8
git merge-base --is-ancestor <merged-upstream-sha> HEAD
```

Expected: clean working tree, visible upstream merge commit, and upstream
ancestry confirmed.
