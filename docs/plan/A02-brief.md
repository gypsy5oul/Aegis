# A02 brief: Bootstrap Go, React, PostgreSQL and CI (GitHub #3)

| Field | Value |
|---|---|
| Item | F01/A02 (GitHub **#3**; F01 tracking **#33**). Requirement R01 (foundation). |
| Status | **Scope approved by the Product Owner on 2026-12-07**, subject to decisions D1–D7 and the follow-up decisions and findings of the same day (Phase 2 deferral, CI egress, Keycloak 26.3.5, A02-06, A02-07, GOV-01). All are recorded in docs/state.md and applied below. **Amended 2026-12-08** (§3 versions, Keycloak runtime roles, §7 item 9): these follow the 2026-12-08 instruction relaying the delegated architect's review and are **pending owner confirmation** where §3's rules reserve them to the owner. **Not started:** the prerequisites in §7 are open. |
| Base | `main` at `5ba5afd` (A01 accepted; TOOL-001, TOOL-002 and PRs #44/#45 merged); re-confirmed at A02 start |
| Backlog acceptance | "Reproduce clean builds and migrations. Demonstrate a failing check blocks the candidate." |
| Sources | ADR-0001 (D1–D8 approved); F01.md §2, §4, §8.1, §9, §10; foundation.md; github-governance.md; owner decisions in docs/state.md |
| Command | `/sd-build F01 A02` on `feat/f01-a02-bootstrap`, in a fresh session, once §7 is closed |

## 1. Scope

**In scope.** A02 delivers a buildable, testable empty foundation:
- **Go module skeleton:** `serve` and `migrate`, strict HTTP defaults, the route inventory, and an injected clock.
- **Database:** role provisioning, kept separate from migration `0001` (§4.1).
- **OpenAPI skeleton.**
- **SPA shell.**
- **Local stack:** PostgreSQL 18, Keycloak with local TLS, and the app.
- **Developer commands:** a `make` interface (§4.2).
- **CI pipeline:** five real, blocking jobs (§5).
- **Isolated dependency verification** (§6).

**Out of scope.** These come later:
- login, sessions and OIDC code (A03);
- catalogue, tickets and idempotency tables (A04);
- the timing probe (A03; it is non-blocking);
- deployment manifests;
- GitHub settings, which are human-owned.

**No speculative work.** No domain tables, no placeholder jobs that pass without doing anything, and no dependencies outside §3.

| ID | A02 evidence |
|---|---|
| T-31 | Migrate an empty database, re-apply (idempotent), then run the additivity lint. A synthetic `0002` test fixture proves two things: the N-1 binary starts against schema N; and a dirty schema, or one below the minimum, refuses to start. |
| T-40 (A02 part) | Role assertions (§4.1):<br>• `aegis_app` and `aegis_admin` have `rolsuper`, `rolcreaterole` and `rolcreatedb` all false, and neither owns the schema.<br>• `aegis_app` has no DDL and only the default privileges designed for it.<br>• `aegis_migrator` owns the schema, is also not superuser, and has neither CREATEROLE nor CREATEDB.<br>The table-level assertions arrive with their tables in A03 and A04. |
| SC-01/02 | A spoofed `Host` gets 421, with no derived `Location`. The route inventory of both listeners equals the allowlist. `/debug/pprof`, `/test-login` and `/metrics` return 404 on the public listener. |
| SC-03 | Server timeouts are set. A 1 MiB body gets 413. |
| SC-04 | CSP, `frame-ancestors`, `nosniff`, and `no-store` on `/api`. Checked in Go tests and in E2E. |
| SC-17h | The canary scanner detects a seeded canary in the collected app, PostgreSQL and Keycloak logs in CI. |
| SC-23 | No outbound dialer, SMTP or webhook. The test profile refuses non-capture sinks. |
| SC-24 harness | Security-event stream with an in-process limiter, plus the test harness. The events themselves arrive in A03 and A04. |
| Clean build | From a fresh clone: `make bootstrap up`, then `make test`, then `make verify`, all green. All five CI jobs green. |
| Failing check blocks | test-engineer's CI-gate test turns `test-backend` red on a disposable branch. After Phase 1, the administrator's GATE (a), (c) and (e) prove that a red check, a direct push and a missing check each block. GATE (b) and (d) are recorded as **DEFERRED** (§2, step 9). |

**Permitted paths.** These go in `docs/evidence/F01-A02.md`.

**Component directories** (the only globs):
- `backend/*`, `web/*`, `contracts/*`, `deploy/local/*` and `tests/e2e/*`.

**Validation scripts and their tests, as exact literals (finding A02-07):**

| Script | Purpose | Test |
|---|---|---|
| `scripts/bootstrap-local` | local secrets and certificates (`make bootstrap`) | covered by `make test` and CI `verify-e2e` |
| `scripts/verify-candidate` | isolated dependency verification (§6) | covered by `make verify` |
| `scripts/ci_trusted_tools.py` | runs `main`'s tooling against the candidate (§5, A02-06) | `tests/scripts/test_ci_trusted_tools.py` |
| `scripts/lint_migrations.py` | migration-additivity lint | `tests/scripts/test_lint_migrations.py` |
| `scripts/lint_routes.py` | route and flag lint (no `test-login`, no bypass variable) | `tests/scripts/test_lint_routes.py` |
| `scripts/scan_canary.py` | SC-17h log canary scan | `tests/scripts/test_scan_canary.py` |
| `scripts/check_licences.py` and `scripts/licence-allowlist.txt` | licence gate on the syft inventory | `tests/scripts/test_check_licences.py` |
| `scripts/check_release_binary.py` | no test-hook symbols, and no test tag in `go version -m` | `tests/scripts/test_check_release_binary.py` |

**Other exact literals:**
- `Makefile`;
- `.github/workflows/ci.yml` and `.gitignore` (both GUARDED);
- `README.md` (the local-setup section).

There are no other wildcards. A script or test not listed here needs a brief amendment.

**Not permitted:**
- `.github/CODEOWNERS` (separate governance PR);
- `.claude/`, `CLAUDE.md` files and `docs/decisions/`;
- `scripts/check_kit.py`, `scripts/sd_scope.py` and `scripts/tests/`.

## 2. Delivery sequence

One writer at a time. The lead checks each diff, and `check-diff` runs after each step.

1. **test-engineer:** writes the failing harness for every row in §1 (red first). This includes the CI-gate test, the T-31 N-1 fixture and the T-40 role-attribute assertions.
2. **lead + security-lead: dependency verification (§3), before anything is installed.** Record, for each entry: the exact version, its source, licence, vulnerability status and checksum or digest. Anything that fails, or anything not in §3: **stop and ask**.
3. **platform-engineer:**
   - `deploy/local/`: compose, the role-bootstrap SQL, the realm template and the app image;
   - `scripts/bootstrap-local`, `scripts/verify-candidate`, the `Makefile`, and the validation scripts in §1, each with its test in `tests/scripts/` written red first;
   - `.github/workflows/ci.yml` (§5);
   - the `.gitignore` additions.
4. **api-engineer:**
   - the `backend/` skeleton and the `backend/tools` module;
   - migration `0001` (schema-version contract and grants only, run as `aegis_migrator`);
   - `sqlc.yaml`;
   - `contracts/openapi.yaml` (health and version endpoints plus the problem+json schema only).
5. **web-engineer:** the `web/` shell (strict TS, CSP-compatible, no inline script), `package-lock.json`, and generated API types.
6. **Lead verification:**
   - `make test` and `make verify` green;
   - the clean-clone build;
   - `check-diff F01 A02`;
   - all CI jobs green on the PR, plus the CI-gate demonstration.
7. **Review:** security-lead (CI, trust boundaries, CO paths, dependencies, database identities), then review-lead (acceptance), then `/sd-review F01 A02`.
8. **Close:** `/sd-close F01 A02`. This produces the PR, which refs #3 and #33, and stops for **human merge**.
9. **Administrator:** Phase 1 (required checks), then Phase 2, recorded in F01-A02.
   - **GATE (a), (c) and (e) are mandatory for closing A02.**
   - **GATE (b) and (d) are recorded as DEFERRED, never PASS,** while the single-maintainer exception applies.
   - They must be activated and run when an independent reviewer is onboarded, and in any case before production deployment.
   - **A02 is not closed before (a), (c) and (e) are recorded.**

## 3. Dependencies and versions (owner Decision 2)

**Selection rules:**
- **Versions:** the newest release with security support and at least one patch release when A02 starts.
- **Pinning:** exact versions with committed lockfiles (`go.sum`, `package-lock.json`). Images are pinned by digest. Actions are pinned by full SHA, with a version comment.
- **Licence:** MIT, Apache-2.0, BSD or ISC. Anything else needs owner approval.
- **Maintenance:** a release within the last 12 months.
- **Vulnerabilities:** no known High or Critical in a reachable path.

**Every version below is a candidate.** Versions marked "verified 2026-12-08" were checked by the delivery lead against official release sources (details given to the owner outside the repository); all others are unverified. Step 2 verifies each one against its official release source and records it in F01-A02. An approval "in principle" becomes effective only once that record exists.

| Component | Purpose | Candidate | Licence | Status |
|---|---|---|---|---|
| Go toolchain | language | newest supported 1.x; `go` and `toolchain` lines in `go.mod` | BSD-3 | ADR-0001 |
| go-chi/chi v5, jackc/pgx v5, pressly/goose v3 | router, driver, migrations | latest | MIT | ADR-0001 |
| sqlc, govulncheck, syft | codegen, vulnerability check, SBOM and licence inventory | latest, through `tool` directives in `backend/tools/go.mod` | MIT, BSD-3, Apache-2.0 | ADR-0001 / **approved in principle (syft)** |
| coreos/go-oidc, x/oauth2 | OIDC | **not installed in A02** (A03) | — | ADR-0001 |
| Node.js + bundled npm | web toolchain | current Active LTS; `.nvmrc` and `engines`; `npm ci --ignore-scripts` | MIT | ADR-0001 (implied) |
| React, Vite, TypeScript, openapi-typescript, Playwright | UI, bundler, types, API types, E2E | latest stable majors, except **TypeScript 5.9.3** (recommended in the 2026-12-08 instruction relaying the delegated architect's review; verified 2026-12-08; **maintenance exception pending owner decision**, §7 item 9, because 5.9.3 is the final 5.x release, published 2025-09-30: it is the only version that satisfies the published `typescript` peer ranges of openapi-typescript 7.13.0 (`^5.x`) and typescript-eslint 8.75.0 (`>=4.8.4 <6.1.0`); no `--force` or `--legacy-peer-deps`; one compiler version) | MIT, Apache-2.0 | ADR-0001 |
| @vitejs/plugin-react | Vite React support | latest | MIT | **Approved in principle** |
| Vitest, @testing-library/react, jsdom | component tests | latest | MIT | **Approved in principle** |
| ESLint, typescript-eslint, eslint-plugin-react-hooks | lint | latest | MIT | **Approved in principle.** The two plugins are needed for TypeScript and React rules. Confirm them at step 2, or drop them. |
| @axe-core/playwright (axe-core) | accessibility checks in E2E | latest 4.x | **MPL-2.0** | **Approved for development and accessibility testing only in the 2026-12-08 instruction; owner confirmation of the MPL-2.0 licence exception pending** (§7 item 9). Scope: as a devDependency outside the production bundle and image. MPL-2.0 is file-level copyleft: an unmodified copy needs no action; any modification or redistribution of its files must be escalated to the owner (source availability and notices). |
| PostgreSQL | database | **18.7** (verified 2026-12-08, within D1), the official image pinned by digest; verified values are recorded in F01-A02 evidence at A02 start | PostgreSQL | **Approved (D1)** for local and pilot |
| Keycloak | local and integration OIDC | Four distinct roles (2026-12-08 instruction): (1) **production compatibility reference: 26.3.5**, not run locally as the default; (2) **local development runtime** and (3) **CI integration runtime**: the same current supported 26.x release from the official `quay.io/keycloak/keycloak` image, pinned by verified digest and recorded in F01-A02 evidence; (4) **production upgrade planning**: owned by the Identity Administrator, outside this repository. Synthetic realms, users and credentials only; never connected to the production identity provider. | Apache-2.0 | **Pending owner confirmation** (§7 item 9): it amends the owner's 2026-12-07 decision that 26.3.5 is the local and integration baseline. A03 tests use standard OIDC behaviour so they hold for both the reference and the runtime. |
| distroless `static` (nonroot) | app runtime image | digest-pinned | Apache-2.0 | **Approved in principle** |
| gitleaks v8 | secret scan | **8.30.1**, official release binary verified against the official checksums file (per the 2026-12-08 instruction relaying the delegated architect's review). The release publishes no signature or provenance attestation, so provenance is recorded as not available. Fallback if checksum verification fails: a pinned Go module build verified by `sum.golang.org`. | MIT | **Approved in principle**; version verified 2026-12-08; never install an unverified binary |
| Redocly CLI | OpenAPI lint | latest, npm devDependency | MIT | **Approved in principle** |
| Migration-additivity lint | `validate` | an in-repository stdlib Python script: existing migration files are immutable; new files may not contain `DROP`, `RENAME` or `ALTER … TYPE` | none | **Approved in principle** |
| `npm audit` | advisory report | built in | — | — |
| GitHub Actions | CI | `actions/checkout`, `actions/setup-go`, `actions/setup-node`, `actions/upload-artifact`, GitHub-authored only, each reviewed and SHA-pinned | MIT | ADR-0001; D6 |

## 4. Local development environment

### 4.1 Database identities (owner Decision 1)

Provisioning the infrastructure is **separate** from schema migrations.

| Identity | Created by | Attributes | Used by |
|---|---|---|---|
| Bootstrap (privileged) | The platform. Locally: the PostgreSQL container's own superuser, used only by `deploy/local/postgres/bootstrap-roles.sql`. In CI: the service container. At pilot: the DBA or platform. | — | **Role provisioning only.** Never used by the app or by the migrator. |
| `aegis_migrator` | The bootstrap step | LOGIN; owns the `aegis` schema; **NOSUPERUSER NOCREATEROLE NOCREATEDB** | `aegis migrate`: approved schema changes and grants on objects it owns |
| `aegis_app` | The bootstrap step | LOGIN; **NOSUPERUSER NOCREATEROLE NOCREATEDB**; owns nothing; DML only through grants | `aegis serve` |
| `aegis_admin` | The bootstrap step | LOGIN; **NOSUPERUSER NOCREATEROLE NOCREATEDB**; no grants until A03 | The kill-switch command (A03). Never available to the serving process. |

- `bootstrap-roles.sql` is idempotent. Passwords come from `local-data/` and are never committed.
- Migrations never create or alter roles. Migration `0001` creates the schema-version contract and uses `ALTER DEFAULT PRIVILEGES FOR ROLE aegis_migrator` to grant `aegis_app` its DML.
- T-40 asserts the role attributes.

### 4.2 Developer commands (owner Decision 5)

The `Makefile` is a thin wrapper; each target is one script or one command. GNU make is a host tool and is not a product dependency.

| Target | Action | Installs dependencies in the authoring tree? |
|---|---|---|
| `make bootstrap` | `scripts/bootstrap-local`. Generates the local CA, TLS certificates, the Keycloak client secret, synthetic user passwords, database role passwords, and cookie and encryption keys into the git-ignored `local-data/` (directory `0700`, files `0600`). Renders the realm from the placeholder template. Idempotent. | No |
| `make up` | Brings up PostgreSQL and Keycloak with compose, then runs `bootstrap-roles.sql` | No (images only) |
| `make dev` | `aegis migrate up` as `aegis_migrator`, then `aegis serve` as `aegis_app`. Go tests and `dev` embed a minimal committed test index, so no web build is needed. | No |
| `make test` | `go vet`, `go test -race ./...` (integration tests against the local PostgreSQL), `python3 -B -m unittest discover -s tests/scripts`, and `check_kit.py`. Web tests run only in `make verify`. | No |
| `make verify` | `scripts/verify-candidate` (§6): web build, type-check, lint, Vitest, Playwright and axe in an isolated worktree, then `check-diff` in the authoring tree | **No**. Installs happen outside the repository only. |
| `make build` | Builds the release binary, with the real SPA embedded, and the app image, using `verify-candidate --build` in the isolated worktree. The image is digest-recorded. | No |
| `make down` | `compose down`. `make down RESET=1` also removes the volumes and `local-data/`. | — |

### 4.3 Stack

| Element | Design |
|---|---|
| Host prerequisites | Go (the version from `go.mod`), Node (`.nvmrc`), Docker Engine or Podman with Compose v2, GNU make, Python 3 (kit and gate) |
| `deploy/local/compose.yaml` | Three services, each image digest-pinned:<br>• **postgres 18:** volume `aegis-pg`.<br>• **keycloak:** `start --import-realm`, HTTPS with the local CA, no dev mode.<br>• **app:** from `deploy/local/Dockerfile`; distroless nonroot; read-only root filesystem; dropped capabilities.<br>All ports are bound to `127.0.0.1` only. |
| Data | Synthetic only (`backend/testdata/seed/`, fixed UUIDs). Local and CI only. |
| Fail-closed defaults | No `test-login` route and no bypass flag. Test hooks exist only under a build tag. The release configuration refuses a non-https or local issuer (SC-22, enforced from A03). |

## 5. GitHub Actions pipeline (`.github/workflows/ci.yml`, owner Decisions 4 and 6)

**Workflow-level settings:**
- **Triggers:** `pull_request` to `main`, and `push` to `main`. **Never `pull_request_target`.**
- **Permissions:** `permissions: {}` at the top; each job grants only `contents: read`. No `id-token`, no write scopes, no secrets.
- **Runner:** `ubuntu-24.04`, pinned. All keys are generated per run.
- **Job hygiene:** a `timeout-minutes` on every job; a `concurrency` group per ref; `actions/checkout` with `persist-credentials: false`.
- **Actions:** every action is reviewed and SHA-pinned.

**Job graph.** `validate` runs **first** and installs **no** dependencies. All other jobs declare `needs: validate`:

```
validate ──┬── test-backend
           ├── test-web
           ├── verify-e2e
           └── supply-chain
```

**`validate`: the scope gate, run with trusted-base tooling**
1. **Check out the PR head**, not the merge ref: `ref: ${{ github.event.pull_request.head.sha }}`, `fetch-depth: 0`, `persist-credentials: false`. HEAD is then detached at the PR head SHA.
2. **Refresh the trusted base ref:** `git fetch --no-tags origin +refs/heads/main:refs/heads/main`. The trusted base is computed by the gate as `merge-base HEAD refs/heads/main`, never taken from the event payload.
3. **Run `main`'s tooling against the candidate** (finding A02-06), through `scripts/ci_trusted_tools.py`.
   - **The problem.** `check_kit.py` locates the repository from its own location (`Path(__file__).resolve().parents[1]`). A copy extracted into `RUNNER_TEMP` therefore inspects the wrong directory. The reviewer reproduced this as `FAIL /tmp/CLAUDE.md`.
   - **The corrected design.** Trusted code (`main`) is kept separate from untrusted content (the candidate):
     1. `git worktree add --detach "$RUNNER_TEMP/kit-candidate" "$HEAD_SHA"` creates a throwaway, full checkout of the PR head. `git archive` is not used, because an `export-ignore` attribute in the candidate could hide files.
     2. Only the tool files in that worktree are replaced with `main`'s versions: `git show refs/heads/main:scripts/check_kit.py > "$RUNNER_TEMP/kit-candidate/scripts/check_kit.py"`.
     3. Run `python3 -B "$RUNNER_TEMP/kit-candidate/scripts/check_kit.py"`. Its `parents[1]` is now the candidate worktree, so `main`'s code inspects the candidate's files.
     4. Remove the worktree. The PR checkout used by the gate is never modified, so `check-diff` is unaffected.
   - **`sd_scope.py`** finds the repository through `git rev-parse --show-toplevel` from its working directory. So `main`'s copy is written to `"$RUNNER_TEMP/sd_scope.py"` and run with the **PR checkout** as the working directory, after step 4. It needs that checkout's branch, index and working-tree state.
   - **The runner script itself** (`scripts/ci_trusted_tools.py`) is executed from `main` (`git show refs/heads/main:…`). The single exception is the A02 PR that introduces it, which runs its own copy; this one-time bootstrap is recorded in F01-A02.
   - **Regression test** `tests/scripts/test_ci_trusted_tools.py`, written red first against a fixture repository with its own `main`:
     - **R1:** the candidate lacks a file the kit requires. Result: FAIL, and every path reported is inside the candidate worktree. Nothing is reported under the runner's temp directory, as in the `/tmp/CLAUDE.md` case.
     - **R2:** the candidate replaces `scripts/check_kit.py` with a stub that always passes, **and** removes a required file. Result: FAIL, because `main`'s code ran.
     - **R3:** a clean candidate. Result: PASS, and the SHA-256 of the executed `check_kit.py` equals that of `git show main:scripts/check_kit.py`.
     - **R4:** the candidate replaces `scripts/sd_scope.py` with an always-pass stub and adds an out-of-scope file. Result: the trusted `check-diff` REJECTs with `PROTECTED scripts/sd_scope.py` and `OUT-OF-SCOPE`.
     - **R5:** after every run, the PR checkout's HEAD, index and working tree are unchanged, and no extra worktree remains registered.
     - **R6 (the reproduction, red):** the old design, with `check_kit.py` extracted directly into a temp directory, reports a path outside the candidate. This proves the test detects A02-06.
4. **Identify the branch.**
   - The branch name comes from `github.head_ref` and is passed through `env:`, never interpolated into `run:`.
   - It must match `^[A-Za-z0-9._/-]{1,100}$`; otherwise the job fails.
   - Then `git switch -c "$HEAD_REF"` at the head SHA. This resolves the detached HEAD for the gate's branch checks.
5. **Apply the branch policy** (table below).
6. **Run the remaining checks**, none of which installs a dependency:
   - trusted `check_kit.py` (step 3);
   - `python3 -B -m unittest discover -s tests/scripts` (the stdlib validation-script tests);
   - gitleaks (a checksum-verified tool binary, fetched only after steps 1–5);
   - the additivity lint;
   - the route and flag lint (no `test-login`, no bypass environment variable).

   Checks that download modules or packages run in later jobs: `go mod verify`, the `sqlc generate` diff and the release-binary checks run in `test-backend`; the OpenAPI lint runs in `test-web`.
7. **On `push` to `main`**, steps 1–5 are replaced by checks against the pushed SHA. No branch policy applies to `main` itself.

**Branch policy.** Branch classes are explicit, and no class silently bypasses scope validation:

| Head branch | Class | Rule in `validate` |
|---|---|---|
| `feat/f<NN>-a<NN>-<slug>` | Application item | Tokens are parsed from the name, and the trusted `sd_scope.py` re-validates them. **`check-diff F<NN> A<NN>` must PASS.** |
| `chore/*`, `docs/*`, `gov/*` | Tooling or governance | No item. **Fails if any changed path falls under an application path**: `backend/`, `web/`, `contracts/`, `deploy/`, `tests/e2e/` or `Makefile`. Changes to `.claude/`, `.github/`, `scripts/` or `docs/decisions/` are listed in the job summary for human review. |
| Any other name (for example a session branch) | Treated as tooling or governance | Same rule. Application changes from a non-item branch **fail** with "application change outside an item branch". |
| A fork PR | Any | Runs only after the administrator approves it (Phase 0). The same rules apply. |

**Jobs after `validate`:**

| Job | Steps | Blocks on |
|---|---|---|
| `test-backend` | `go mod verify`; the `sqlc generate` diff; the release-binary checks (no test-hook symbols, no test tag in `go version -m`); `go vet`; `go test -race ./...`; a digest-pinned PostgreSQL 18 service; `bootstrap-roles.sql`; `migrate up` as `aegis_migrator`; the integration suite (T-31, T-40, SC-01 to SC-03, SC-23, the SC-24 harness) | Failure, a missing job, or a flaky critical case |
| `test-web` | `npm ci --ignore-scripts`; `tsc --noEmit` (strict); ESLint; Vitest; Redocly OpenAPI lint | Failure |
| `verify-e2e` | `bootstrap-local` (per-run keys); compose with PostgreSQL, Keycloak and the app; Playwright smoke tests (SC-04, the SPA shell loads under CSP); axe; the SC-17h canary scan of the collected logs. Traces are uploaded on failure only, after the scan, with 3-day retention. | A leak, a header failure, or a canary found |
| `supply-chain` (light) | govulncheck; an `npm audit` report; the syft SBOM and licence inventory, checked against the allowed list | A known High or Critical in a reachable path, or a disallowed licence |

**CI isolation (Decision 6).**
- GitHub-hosted ephemeral runners are **provisionally acceptable** for synthetic workloads.
- CI must never hold production or deployment credentials, a cloud identity, write tokens, or corporate network access.
- **Unrestricted hosted-runner egress (B8) was accepted temporarily** by the Product Owner on 2026-12-07, for synthetic development workloads only.
  - **Conditions:**
    - GitHub-hosted ephemeral runners;
    - no production or deployment credentials;
    - a read-only repository token;
    - no cloud identity;
    - SHA-pinned actions;
    - no corporate network connectivity.
  - **Expiry:** before pilot deployment, or when the CI trust boundary changes, whichever comes first.
- These CI controls are **not** evidence of agent-container isolation, which is attested separately (RISK-06, part A).

**Residual risk.**
- A `pull_request` workflow runs the PR's own version of `ci.yml`, so a PR can edit the gate's invocation.
- Mitigations:
  - `ci.yml` is GUARDED, so it must be listed as a literal permitted path;
  - `.github/` is in CODEOWNERS;
  - a required check that is renamed or removed never reports, and the PR stays blocked (GATE (e));
  - the human merge review.
- While D-A applies, that review is self-review. GitHub's "required workflows" feature would close this gap, but it is organisation-only.

## 6. Isolated dependency verification (owner Decision 4 of 2026-12-05)

**Principle:** the **authoring worktree never holds installed dependencies**, so `check-diff` stays strict and nothing is broadly excluded.
- **Go:** modules and build caches live in `GOMODCACHE` and `GOCACHE`, outside the repository.
- **npm, Playwright and the web build** run only inside `scripts/verify-candidate`, which `make verify` and `make build` call:
  1. Refuse to run if the authoring tree is dirty, or if the target path is inside the repository.
  2. `git worktree add --detach "$TMPDIR/aegis-verify-<sha>" <sha>`.
  3. Install, build and test there.
  4. Remove the worktree when done, or keep it with `--keep`.
- **Order:** commit to the feature branch, then `make verify`, then `check-diff` in the authoring tree.
- **Safety net:** `check-diff` already fails closed if a protected file appears inside a mistakenly installed, ignored `node_modules/`. Python tooling runs with `-B`.
- **CI:** `validate` runs before any dependency installation (§5).
- **If a tool insists on `web/node_modules` inside the authoring tree:** stop and ask the owner. Do not add an exclusion.

## 7. Prerequisites and open items

The live status of these is tracked **outside this public repository**. No setting is claimed as applied until the administrator has verified it.

| # | Item | Status | Owner |
|---|---|---|---|
| 1 | Phase 0 settings under §2a and D-A: <br>• PRs required, with **0 approvals**;<br>• **most-recent-push approval off** and **code-owner approval off**, temporarily;<br>• CODEOWNERS retained;<br>• direct pushes, force pushes and deletion of `main` blocked;<br>• **no bypass**, administrator included;<br>• the `v*` tag ruleset, code-security features, Actions policy, auto-merge off, and the Claude App limited to this repository. | **Decided, not yet applied or verified.** Blocks the build. | Administrator |
| 2 | CODEOWNERS, through the separate governance PR, then placed at `.github/CODEOWNERS` by the administrator | Proposed | Administrator |
| 3 | RISK-06 part A: **agent-container isolation**, attested with `docs/plan/RISK-06-attestation.md` | Open. Blocks the build. | Administrator / Security Owner |
| 4 | RISK-06 part B: CI constraints (§5), verified in the A02 review | Designed | security-lead, then the administrator |
| 5 | Unrestricted hosted-runner egress (B8) | **Accepted temporarily** on the §5 conditions. It expires before pilot, or on a change to the CI trust boundary. It does **not** satisfy item 3. | Product Owner |
| 6 | Central Keycloak version | **Resolved: 26.3.5 as the production compatibility reference** (Google Workspace upstream in production; the Google Workspace upstream is not reproduced locally). Amended 2026-12-08 (pending owner confirmation, item 9): local and CI runtimes use the current supported 26.x release recorded in §3, not the reference version. The actual integration and security validation (OIDC, PKCE, token rotation, logout, session revocation) **remain required in A03**, before A03 is accepted. Local Keycloak uses synthetic identities, binds to `127.0.0.1` only and has no external access. | Identity Administrator (version); A03 (validation) |
| 7 | Dependency verification records in F01-A02 (§3) | At step 2 | lead + security-lead |
| 8 | GATE (b) and (d) | **DEFERRED, never PASS**, during the single-maintainer exception. They are activated when an independent reviewer is onboarded, and before production. | Administrator |
| 9 | Owner confirmation of the 2026-12-08 dependency directions: the axe-core MPL-2.0 licence exception (development and test only), the TypeScript 5.9.3 maintenance exception, and the Keycloak local and CI runtime differing from the 26.3.5 reference | **Open.** Needed before A02 step 2 uses them. | Product Owner |

## 8. Risks and rollback

- **Rollback:** revert the A02 merge. Nothing is deployed beyond local and CI.
- **Migrations:** migration `0001` is additive. Role bootstrap is idempotent. Down migrations are local only.
- **Keycloak's CI cost** (estimated at 30–60 s and 0.5–1 GB) is measured in A02. If it is too slow, use a health-only smoke test until A03.
- **A workflow that edits itself** (§5) remains a residual risk until code-owner review is independent, or until required workflows become available.
- **CI egress** was accepted temporarily (§5). Review it before pilot, or on any change to the CI trust boundary.
- **Keycloak baseline drift:** production may patch beyond 26.3.5, and the local and CI runtime may differ from the reference. A03 tests must rely on standard OIDC behaviour, not version-specific behaviour. Any change to the reference or the runtime goes through the owner, and is re-validated in A03 or later.
