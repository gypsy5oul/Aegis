# A02 brief: Bootstrap Go, React, PostgreSQL and CI (GitHub #3)

| Field | Value |
|---|---|
| Item | F01/A02 (GitHub **#3**; F01 tracking **#33**). Requirement R01 (foundation). |
| Status | **Proposed brief, for independent owner review.** Not started: the governance prerequisites in §7 are open. |
| Base | `main` at `8f79166` (A01 accepted; TOOL-001/TOOL-002 merged) |
| Backlog acceptance | "Reproduce clean builds and migrations. Demonstrate a failing check blocks the candidate." |
| Sources | ADR-0001 (D1–D8 approved), F01.md §2, §4, §8.1, §9, §10; github-governance.md; owner decisions of 2026-12-05 in docs/state.md |
| Command | `/sd-build F01 A02` on `feat/f01-a02-bootstrap`, in a fresh session, once §7 is closed. The gate already passes for A02 on `main`. |

## 1. Scope

**In scope.** A02 delivers a buildable, testable empty foundation:
- **Go module skeleton:** `serve` and `migrate`, strict HTTP defaults, the route inventory, and an injected clock.
- **Migration `0001`:** roles, grants and the schema-version contract only.
- **OpenAPI skeleton.**
- **SPA shell.**
- **Local stack:** PostgreSQL, Keycloak with local TLS, and the app.
- **CI pipeline:** five real, blocking jobs.
- **Isolated dependency verification.**

**Out of scope.** These come later:
- login, sessions and OIDC code (A03);
- catalogue, tickets and idempotency tables (A04);
- the timing probe (A03; it is non-blocking);
- deployment manifests (later features);
- GitHub settings, which are human-owned.

**No speculative work.** No domain tables and no placeholder jobs that pass without doing anything (CLAUDE.md: "no stub success").

### Acceptance and test evidence (F01.md §8.1)

| ID | A02 evidence |
|---|---|
| T-31 | Migrate an empty database, re-apply (idempotent), then run the additivity lint. A synthetic `0002` test fixture proves two things: the binary built against schema N-1 starts against schema N; and a dirty schema, or one below the minimum, refuses to start. |
| T-40 (A02 part) | Role assertions: `aegis_app` does not own the schema, has no DDL, and default privileges are as designed; `aegis_admin` has no grants yet. The table-level assertions arrive with their tables in A03 and A04. |
| SC-01/02 | A spoofed `Host` gets 421, with no derived `Location`. The route inventory of both listeners equals the allowlist. `/debug/pprof`, `/test-login` and `/metrics` return 404 on the public listener. |
| SC-03 | Server timeouts are set. A 1 MiB body gets 413. |
| SC-04 | CSP, `frame-ancestors`, `nosniff`, and `no-store` on `/api`. Checked in Go tests and in E2E. |
| SC-17h | The canary scanner detects a seeded canary in the collected app, PostgreSQL and Keycloak logs in CI. |
| SC-23 | No outbound dialer, SMTP or webhook. The test profile refuses non-capture sinks. |
| SC-24 harness | Security-event stream with an in-process limiter, plus the test harness. The events themselves arrive in A03 and A04. |
| Clean build | From a fresh clone: `scripts/bootstrap-local`, the compose stack up, `migrate up`, all jobs green, no network beyond package registries and image pulls. |
| Failing check blocks | test-engineer's CI-gate test (a deliberately failing test in a disposable branch) turns `test-backend` red. The administrator's GATE (a)–(e) after Phase 1 proves that a red check blocks the merge. |

### Permitted paths

These go in `docs/evidence/F01-A02.md`:
- `backend/*`, `web/*`, `contracts/*`, `deploy/local/*`, `tests/e2e/*`;
- `scripts/bootstrap-local` and `scripts/verify-candidate`;
- the exact literals `.github/workflows/ci.yml` and `.gitignore` (both GUARDED);
- `README.md` (the local-setup section).

**Not permitted:**
- `.github/CODEOWNERS` (human-authored, Phase 0);
- `.claude/`, `CLAUDE.md` files and `docs/decisions/`;
- `scripts/check_kit.py`, `scripts/sd_scope.py` and `scripts/tests/`.

## 2. Delivery sequence

One writer at a time. The lead checks each diff, and `check-diff` runs after each step.

1. **test-engineer:** writes the failing harness for every row in §1 (red first). This includes the CI-gate test and the T-31 N-1 fixture.
2. **lead + security-lead: dependency review (§3), before anything is installed.** Owner approval is needed for any entry marked **APPROVAL**. If a candidate fails review: **stop and ask**.
3. **platform-engineer:**
   - `deploy/local/` (compose, realm template, app image);
   - `scripts/bootstrap-local` and `scripts/verify-candidate`;
   - `.github/workflows/ci.yml` (§5);
   - the `.gitignore` additions.
4. **api-engineer:**
   - `backend/` skeleton and `go.mod` with the tools module (§3);
   - migration `0001`;
   - `sqlc.yaml`;
   - `contracts/openapi.yaml` (health and version endpoints plus the problem+json schema only).
5. **web-engineer:** `web/` shell (strict TS, CSP-compatible, no inline script), `package-lock.json`, and generated API types.
6. **Lead verification:**
   - `scripts/verify-candidate` green;
   - the clean-clone build;
   - `check-diff F01 A02`;
   - every job green on the PR, plus the CI-gate demonstration.
7. **Review:** security-lead (CI, trust boundaries, CO paths, dependencies), then review-lead (acceptance), then `/sd-review F01 A02`.
8. **Close:** `/sd-close F01 A02`. This produces the PR, which refs #3 and #33, and stops for **human merge**.
9. **Administrator:** Phase 1 (required checks), then Phase 2 (GATE (a)–(e)), recorded in F01-A02. **A02 is not closed before Phase 2.**

## 3. Dependency and version matrix

**Selection rules:**
- **Currency:** the newest stable release line that has security support and at least one patch release at the time A02 starts.
- **Pinning:** exact versions, recorded in lockfiles; `go.sum` and `package-lock.json` are committed.
- **Images:** pinned by digest. **Actions:** pinned by full SHA, with a version comment.
- **Licence:** MIT, Apache-2.0, BSD or ISC. Anything else needs owner approval.
- **Maintenance:** a release within the last 12 months.
- **Vulnerabilities:** no known High or Critical in a reachable path.

The versions below are **candidate lines from the planner's knowledge (mid-2026). Each must be verified against the official release source during step 2** and recorded, with checksum or digest, in F01-A02.

| Component | Purpose | Candidate | Licence | Status |
|---|---|---|---|---|
| Go toolchain | language | newest supported 1.x (1.26 or later); `go` and `toolchain` lines in `go.mod` | BSD-3 | ADR-0001 |
| go-chi/chi | router | v5 latest | MIT | ADR-0001 |
| jackc/pgx | driver and pool | v5 latest | MIT | ADR-0001 |
| sqlc | query codegen | v1 latest | MIT | ADR-0001 |
| pressly/goose | migrations (library use inside `aegis migrate`) | v3 latest | MIT | ADR-0001 |
| govulncheck | Go vulnerability check | latest | BSD-3 | ADR-0001 |
| coreos/go-oidc, x/oauth2 | OIDC | **not installed in A02** (A03) | — | ADR-0001 |
| Node.js | web toolchain | current Active LTS (verify: 26 or 24); `.nvmrc` + `engines` | MIT | ADR-0001 (implied) |
| npm | package manager | the version bundled with that Node; `npm ci --ignore-scripts` | Artistic-2.0 | ADR-0001 (implied) |
| React, react-dom | UI | 19 latest | MIT | ADR-0001 |
| Vite, @vitejs/plugin-react | bundler | latest stable major | MIT | ADR-0001 (the plugin is **APPROVAL**) |
| TypeScript | types | latest stable 5.x/6.x (no native preview) | Apache-2.0 | ADR-0001 |
| openapi-typescript | generated API types | v7 latest | MIT | ADR-0001 |
| Playwright (+ browsers, cached outside the repo) | E2E | latest 1.x | Apache-2.0 | ADR-0001 |
| Vitest, @testing-library/react, jsdom | component tests (`test-web`) | latest | MIT | **APPROVAL**: not in ADR-0001 |
| ESLint, typescript-eslint, eslint-plugin-react-hooks | lint (`test-web`) | latest | MIT | **APPROVAL** |
| PostgreSQL image | database | 18.x (the newest major with at least 2 minor releases); must match the pilot platform's supported major | PostgreSQL | **Owner confirmation** of the pilot major |
| Keycloak image | local OIDC | **the same major as the central Keycloak** (D4 parity) | Apache-2.0 | **Input needed**: the central version |
| App runtime image | non-root static Go binary | distroless `static` (nonroot tag), digest-pinned | Apache-2.0 | **APPROVAL** |
| Secret scanner | `validate` | gitleaks v8 (binary, checksum-verified) | MIT | Recommended (TBD list) |
| OpenAPI linter | `validate` | Redocly CLI (alternative: vacuum, a Go binary) | MIT | Recommended (TBD list) |
| Accessibility engine | E2E | @axe-core/playwright | **MPL-2.0** (test-only) | **APPROVAL** (licence) |
| Licence inventory and SBOM | `supply-chain` | syft (Go modules and npm lockfile, licences included) | Apache-2.0 | Recommended (TBD list) |
| Migration-additivity lint | `validate` | an in-repo stdlib Python script: existing migrations are immutable; rejects `DROP`, `RENAME` and `ALTER … TYPE` in new files | — (no dependency) | **APPROVAL** (no mature licence-clean candidate known; squawk to be checked) |
| npm advisories | `supply-chain` | `npm audit --omit=dev` | — | built in |
| GitHub Actions | CI | `actions/checkout`, `actions/setup-go`, `actions/setup-node`, `actions/upload-artifact`, GitHub-authored only, SHA-pinned | MIT | ADR-0001 |

**Tools module.** sqlc, govulncheck and syft are pinned through a separate `backend/tools/go.mod` using `tool` directives, run as `go tool …`. This keeps them out of the application's dependency graph. gitleaks is installed from a checksum-pinned release binary.

## 4. Local development environment

| Element | Design |
|---|---|
| Host prerequisites | Go (the version from `go.mod`), Node (`.nvmrc`), Docker Engine or Podman with Compose v2, Python 3 (kit and gate only) |
| `scripts/bootstrap-local` | Idempotent. Generates the following into the git-ignored `local-data/` (mode `0700`, files `0600`): a local CA plus TLS certificates for `aegis.localhost` and `keycloak.localhost`; the Keycloak client secret; passwords for the two synthetic users; cookie and encryption keys. Renders the realm from the committed template `deploy/local/keycloak/realm-aegis-local.json`, which contains placeholders only. **No secret is ever committed.** |
| `deploy/local/compose.yaml` | Three services, each image digest-pinned:<br>• **postgres:** volume `aegis-pg`; bootstrap creates the roles `aegis_owner`, `aegis_app` and `aegis_admin`.<br>• **keycloak:** `start --import-realm`, HTTPS with the local CA, no dev mode.<br>• **app:** built from `deploy/local/Dockerfile`, non-root, read-only root filesystem, dropped capabilities.<br>All ports are bound to `127.0.0.1` only. |
| Developer loop | `scripts/bootstrap-local`, then `docker compose -f deploy/local/compose.yaml up -d postgres keycloak`, then `go run ./backend/cmd/aegis migrate up`, then `go run ./backend/cmd/aegis serve`. The SPA is built into the binary through `go:embed`. Go tests embed a minimal committed test index, so they run without a web build. Release and E2E builds embed the real `web/dist`, which is built only in the verification worktree or in CI. A Vite dev server is optional and proxies to the same origin. |
| Data | Synthetic only (`backend/testdata/seed/`, fixed UUIDs). Local and CI only. |
| Reset | `docker compose … down -v`, then delete `local-data/`. |
| Fail-closed defaults | The release configuration refuses a non-https or local issuer (SC-22, enforced from A03). There is no `test-login` route and no bypass flag. Test hooks exist only under a build tag. |

## 5. GitHub Actions pipeline (`.github/workflows/ci.yml`)

**Workflow-level settings:**
- **Triggers:** `pull_request` to `main`, and `push` to `main`. **Never `pull_request_target`.**
- **Permissions:** `permissions: {}` at the top; each job grants only `contents: read`. No OIDC token.
- **Secrets:** none. All keys are generated per run by `scripts/bootstrap-local`.
- **Runner:** `ubuntu-24.04`, pinned, not `-latest`.
- **Job hygiene:** a `timeout-minutes` on every job; a `concurrency` group per ref; `actions/checkout` with `persist-credentials: false`.
- **Caches:** setup-go and setup-node caches only. Pull requests cannot write to `main`'s caches.
- **Artefacts:** Playwright traces are uploaded on failure only, with 3-day retention, and only after the canary scan passes.

| Job (required in Phase 1) | Steps | Blocks on |
|---|---|---|
| `validate` | 1. `check_kit.py`, run with `-B`.<br>2. **check-diff (item branches only).** The PR branch name comes from `GITHUB_HEAD_REF` and is passed through `env`, never interpolated. Run `git fetch origin +refs/heads/main:refs/heads/main`, check out a local branch of that name, then `sd_scope.py check-diff`. The item tokens come from the branch; the script re-validates them.<br>3. Secret scan (gitleaks).<br>4. OpenAPI lint.<br>5. Additivity lint.<br>6. Route and flag lint (no `test-login`, no bypass environment variable).<br>7. `go mod verify`, and `npm ci --ignore-scripts` against the lockfile.<br>8. A `sqlc generate` diff.<br>9. Release-binary checks: no test-hook symbols, and no test tag in `go version -m`. | Any failure, drift or credential |
| `test-backend` | `go vet`; `go test -race ./...`; a digest-pinned PostgreSQL service container; `migrate up` with the real roles, then the integration suite (T-31, T-40, SC-01 to SC-03, SC-23, the SC-24 harness) | Failure, a missing job, or a flaky critical case |
| `test-web` | `tsc --noEmit` (strict), ESLint, Vitest component tests | Failure |
| `verify-e2e` | `bootstrap-local` (per-run keys), the compose stack (PostgreSQL, Keycloak, app), Playwright smoke tests (SC-04 headers, the SPA shell loads under CSP), axe checks, and the SC-17h canary scan of the collected logs | A leak, a header failure, or a canary found |
| `supply-chain` (light) | govulncheck; an `npm audit` report; the syft SBOM and licence inventory, checked against the allowed list | A known High or Critical in a reachable path, or a disallowed licence |

The non-blocking `timing-probe` is added in A03, where SC-12 first applies. **Gap (RISK-06): hosted runners have unrestricted egress.** The mitigations are no secrets, a read-only token and pinned inputs. Restricting egress would need an extra action or self-hosted runners, so that is an owner decision and is not part of A02.

## 6. Isolated dependency verification (owner Decision 4)

**Principle:** the **authoring worktree never holds installed dependencies**, so `check-diff` stays strict and nothing is broadly excluded.
- **Go:** modules and build caches live in `GOMODCACHE` and `GOCACHE`, outside the repository. Nothing to do.
- **npm, Playwright and the web build:** these run only in a **verification worktree outside the repository**, using `scripts/verify-candidate`:
  1. Refuse to run if the authoring tree is dirty, or if the target path is inside the repository.
  2. `git worktree add --detach "$TMPDIR/aegis-verify-<sha>" <sha>`.
  3. `npm ci --ignore-scripts`, then the web build, type-check, lint, Vitest and Playwright.
  4. Remove the worktree when done, or keep it with `--keep`.
- **Order of checks:**
  - Agents commit to the feature branch, run `verify-candidate`, and run `check-diff` in the authoring tree.
  - `check-diff` already fails closed if a protected file appears inside an ignored `node_modules/` by mistake. That is the safety net.
  - Python tooling runs with `-B` / `PYTHONDONTWRITEBYTECODE=1`.
- **CI:** `validate` runs `check-diff` in the fresh checkout **before** `npm ci`. Other jobs install afterwards.
- **If a tool insists on `web/node_modules` inside the authoring tree:** stop and ask the owner. Do not add an exclusion.

## 7. Prerequisites before `/sd-build F01 A02`

The live status of these is tracked **outside this public repository**, by the administrator.

| # | Prerequisite | Owner |
|---|---|---|
| 1 | Phase 0 P0-1 to P0-8 applied and verified under §2a: the `main` ruleset with an empty bypass list, the `v*` tag ruleset, the code-security features, the Actions policy, auto-merge off, the Claude App limited to this repository, a human-authored CODEOWNERS, and the direct-, force-push and deletion refusals recorded | Administrator |
| 2 | Decision D-A: "most recent push approval" and "code-owner review" stay off while §2a applies | Product Owner |
| 3 | RISK-06 attestation: credential-free ephemeral agent containers, restricted agent egress (policy named), and CI constraints as in §5 | Administrator / Security Owner |
| 4 | The central Keycloak version, so local parity can be pinned (D4) | Identity Administrator |
| 5 | The pilot PostgreSQL major version | Product Owner / platform |
| 6 | Approval of the **APPROVAL** entries in §3 | Product Owner |

Items 4 to 6 can instead be decided during step 2 of the sequence. Items 1 to 3 must be closed before the build starts.

## 8. Risks and rollback

- **Rollback:** revert the A02 merge. Nothing is deployed beyond local and CI.
- **Migrations:** migration `0001` is additive. Down migrations are local only.
- **Keycloak's resource cost in CI** (estimated at 30–60 s and 0.5–1 GB) is to be measured in A02. If it is too slow, `verify-e2e` keeps Keycloak but uses a lighter health-only smoke test until A03.
- **A required check that never reports** (renamed or removed) blocks merges. This is intended, and GATE (e) verifies it.
- **CI egress is unrestricted** (§5 gap). Accepted only with no secrets and a read-only token.
