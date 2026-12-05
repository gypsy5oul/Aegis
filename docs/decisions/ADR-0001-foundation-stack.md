# Decision or slice brief — ADR-0001 Foundation stack and F01 platform choices

| ID | Date | Owner | Status | Base revision |
|---|---|---|---|---|
| ADR-0001 (backlog F01/A01; GitHub #1, owner-supplied mapping) | 2026-12-05 | **Product/engineering owner — to be named by a human** | **proposed** | `85f8858a57ac0643c086e87b566417c3396fd814` |

## Problem and requirement IDs

F01 needs one small, verifiable path, from Keycloak login to creating and privately retrieving one synthetic ticket (R01, R02, R03). The path must not preclude routing, lifecycle, timers, transfer, reporting or import (R04–R17).

| Item | Detail |
|---|---|
| Actors | Requesters A and B (synthetic); later engineers, leads, watchers and the worker |
| Data | Principals, sessions, a fixed catalogue, tickets, idempotency records, audit events |
| Trust boundaries | Browser → ingress → Go binary (BFF + API) → PostgreSQL; Go binary ↔ Keycloak. See [foundation.md §4](../plan/foundation.md). |
| Exclusions | Production infrastructure, GitHub configuration, real identities, email and Chat egress, worker, outbox |

The roadmap records a *proposed* stack (docs/roadmap.md "First slice contract"). A01 asks for the stack decision, the trust diagram, the risk owners and the F01 API contract to be recorded before coding.

## Options and recommendation

### D1 Overall shape — **recommend: proposed stack, one Go binary**

| Option | Trade-offs | Maintenance | Reversibility |
|---|---|---|---|
| **A. Go (Chi, pgx, sqlc) API + same-origin BFF in one binary; Vite React TS SPA served by that binary; PostgreSQL** (roadmap) | Strong typing and concurrency on the server. Explicit SQL makes scoped queries reviewable. SPA suits the R07 roster and R16 dashboards. Cost: two toolchains, an npm supply chain, keeping API types in sync, CSP/CSRF surface. | Medium | API contract allows the UI to be replaced |
| B. Go server-rendered templates + progressive enhancement, same binary (architecture-lead's **lower-complexity alternative**) | One toolchain, no npm, simpler CSP. Cost: rewrites the roadmap and web/CLAUDE.md. Either drops the `/api/v1` contract (C9) or keeps two surfaces. Weaker UX for roster and dashboards. | Low | Hard to move to an SPA later |
| C. Separate BFF service + separate API | Extra hop, deploy unit and trust boundary, no gain at this scale | High | — |

**Strongest reason to reject A** (architecture-lead): F01 is mostly forms and lists, and its main risks (authorisation, routing, clocks) are server-side. The SPA adds supply-chain and contract-drift cost without reducing those risks.

**Why A is still recommended:**
- It is the recorded roadmap direction, and changing it needs this ADR.
- The extra cost can be bounded:
  - a minimal reviewed front-end dependency set;
  - `npm ci --ignore-scripts` with a lockfile;
  - contract-first OpenAPI with generated TS types;
  - no client-side authorisation.
- **Trigger to revisit:** if the A02 dependency review cannot accept the npm set, fall back to B before A04.

### D2 Data access and migrations — **recommend: pgx + sqlc + goose; separate migrator and app roles**

- sqlc generates typed code from static SQL. Every read query takes the scope parameter explicitly.
  - **Limitation:** dynamic filters and sorts (F06 reports) cause query explosion. A confined query builder that must compose with the shared scope function goes through its own ADR in F06.
- Migration tool candidates:

  | Tool | Licence (to verify in A02) | Notes |
  |---|---|---|
  | goose | MIT | Embedded SQL, per-file no-transaction for `CONCURRENTLY` |
  | golang-migrate | MIT | Awkward "dirty" state recovery |
  | tern | MIT | Small community |
  | Atlas | Apache-2.0 core | Commercial lint and cloud features; paid-service question |

  **goose recommended.**
- `aegis migrate` runs as a separate job under `aegis_migrator`, which owns the tables.
- `aegis_app` has DML only. It is **not** the table owner. On `audit_event` it has INSERT only, with no RETURNING.
- Each binary declares a minimum compatible schema version and accepts newer additive versions. This makes rollback by redeploying N-1 possible.

### D3 Ticket identifier — **recommend: UUIDv4 in paths + separate `display_number`**

- `{id}` is a server-generated UUIDv4.
- `display_number` comes from a global identity sequence and is shown as a reference. The prefix is TBD and can wait until F07. It is never used for lookup or authorisation.
- The Redmine original ID goes in a separate unique, nullable `legacy_reference` column (F07), so the two namespaces can't collide.
- **Residual risk:** sequence gaps let B infer organisation-wide ticket volume, but nothing about A's ticket. This is low impact, but it is a count-inference question under R03, so **the owner must accept or reject it**. The alternative is random short codes, which cost collision retries and are harder to read over the phone.
- UUIDv7 was rejected because it embeds the creation time and gives no benefit at this scale.

### D4 Local OIDC — **recommend: pinned Keycloak container with committed synthetic realm and local TLS**

- Same discovery, JWKS, claims, `sid`, `iss` parameter and end-session behaviour as the central Keycloak.
- No Google broker locally. Two synthetic users: `requester-a@example.test` and `requester-b@example.test`.
- The local client secret and TLS CA are **generated at bootstrap** and never committed.
- There is no HTTP-issuer branch, so no bypass flag.
- Negative token cases (wrong `iss`, wrong `aud`, `alg=none`, expired, bad signature) run in Go `_test.go` code using a test-only signing key against the **same validator**. None of it is compiled into the release binary.
- The release config refuses a non-https or local issuer (SC-22).
- Cost: roughly 30–60 s startup and around 0.5–1 GB memory in CI. Both figures to be verified in A02.
- Rejected: lightweight mocks, because the validation path diverges.

### D5 Session model — **recommend: opaque server session in PostgreSQL, `__Host-` cookie, SameSite=Strict**

- Cookie properties: 256-bit random token, stored only as a SHA-256 hash, rotated at login, `__Host-aegis_sid` (Secure, HttpOnly, SameSite=Strict, Path=/).
  - The pre-auth binding cookie is `__Host-aegis_login` with SameSite=Lax and a lifetime of ≤ 5 min.
- CSRF: a synchronizer token bound to the session, sent as `X-CSRF-Token`, plus `Origin`/`Sec-Fetch-Site` checks and a required `Content-Type: application/json` on unsafe methods.
- Proposed values (owner may change):

  | Setting | Value |
  |---|---|
  | Idle expiry | 30 min |
  | Absolute expiry | 12 h |
  | `last_seen` write | at most once per minute |

- Architecture-lead proposed Lax for the session cookie. Strict was chosen because the SPA document is public and every data call is a same-origin fetch. A03 Playwright must prove the login redirect still works.
- Pre-auth state (state, nonce, PKCE verifier, return path) lives in the encrypted, authenticated `__Host-aegis_login` cookie, so anonymous login writes no DB rows (threat-model A-22).
- Logout is a top-level form POST. The BFF holds the ID token, encrypted (`id_token_ciphertext`), only to send `id_token_hint` to end-session. It contains personal data and is covered by RISK-14.
- Only user-initiated requests slide the idle window. Background SPA calls do not.
- The SPA warns before idle expiry and offers to extend the session (WCAG 2.2.1).

### D6 Revocation mechanism (R01/C4) — **recommend: periodic refresh revalidation + kill switch; back-channel logout optional later**

| Option | Assessment |
|---|---|
| **Revalidate every N min (proposed N = 5) by refreshing with Keycloak**. The refresh token is stored server-side, **encrypted** with an app key held as a secret reference. Revalidation is **single-flight** per session (compare-and-set on `revalidated_at`), so parallel requests cannot double-refresh under token rotation. `invalid_grant` or a disabled user revokes the session. **Transport errors or Keycloak 5xx give a bounded grace period that never exceeds the revocation target** (proposed), after which the session returns 401. | Fails closed within the target. One Keycloak call per N per active session. A Keycloak outage longer than the grace period logs users out. **The owner chooses** between this availability trade-off and strict fail-closed (grace = 0). **Recommended: grace as described.** |
| App kill switch (revoke all sessions for a principal) | Required for incident response (docs/operations.md). **Recommended.** |
| OIDC back-channel logout | Near-instant, but a lost push fails open and it adds an inbound endpoint. Optional, before pilot. Store `idp_sid` now. |
| Introspection on every request | Rejected (availability coupling). |

- **Gap outside Aegis:** suspending a user in Google Workspace may not end the brokered Keycloak user or SSO session. The end-to-end target needs Keycloak-side sync, an SSO max lifetime no longer than the target, or an offboarding runbook. This is a **pilot blocker (RISK-01), owned by the identity administrator**.
- The 15-minute target is a configurable placeholder.
- **Trust-boundary note:** storing encrypted refresh tokens in PostgreSQL is a new sensitive asset and needs owner approval (CLAUDE.md: "Ask the owner before changing a trust boundary").

### D7 Authorisation enforcement — **recommend: central policy + single scoped query; RLS prerequisites now, decision in F02**

- One policy module returns either an action decision (`ticket.create`) or a read scope predicate (`ticket.read`/`ticket.list`). Detail and list both use the same predicate.
- F01 prerequisites, at near-zero cost:
  - the app role is not the table owner;
  - every request runs in an explicit transaction;
  - `SET LOCAL aegis.principal_id` is set per transaction.
- Compensating test SC-20: run every sqlc read query as B against A's data and expect zero rows.
- **Security-lead dissent:** enable narrow RLS on `ticket` in F01, because retrofitting costs more later.
- **Lead position:** enabling RLS in F02 is an additive, non-destructive migration once the prerequisites exist. Deciding it together with the membership model avoids drift between SQL and Go policy. **Owner decides.**

### D8 Jobs and outbox — **recommend: none in F01**

- No outbox or worker in F01, and River is evaluated in F05 (roadmap).
- Constraint recorded now: outbox and job rows will carry IDs and event kinds, never rendered ticket text. The worker rechecks grants and state when a job runs.

### Dependencies (proposed; each needs the A02 review of purpose, licence, maintenance and vulnerabilities before adoption)

Go side:

| Component | Purpose | Licence (verify) |
|---|---|---|
| Go toolchain (pinned) | language | BSD-3 |
| go-chi/chi v5 | router | MIT |
| jackc/pgx v5 | PostgreSQL driver | MIT |
| sqlc (build tool) | query codegen | MIT |
| pressly/goose v3 | migrations | MIT |
| coreos/go-oidc v3 | ID token validation | Apache-2.0 |
| golang.org/x/oauth2 | code exchange and PKCE | BSD-3 |

Web side:

| Component | Purpose | Licence (verify) |
|---|---|---|
| Vite | bundler | MIT |
| React | UI | MIT |
| TypeScript | types | Apache-2.0 |
| openapi-typescript (or equivalent) | generated API types | MIT |
| Playwright | E2E | Apache-2.0 |

Images and tools:

| Component | Purpose | Licence (verify) |
|---|---|---|
| PostgreSQL image (major version TBD in A02) | database | PostgreSQL |
| Keycloak image (version TBD in A02) | local OIDC | Apache-2.0 |
| govulncheck | Go vulnerability check | BSD-3 (verify) |
| Secret scanner, OpenAPI linter, accessibility engine, licence-inventory tool, migration-additivity lint | Validate, Verify and supply-chain stages | **TBD in A02. If no candidate passes review, stop and ask the owner.** |

Pin images by digest and GitHub Actions by commit SHA. Run `npm ci --ignore-scripts` and `go mod verify`.

## Delivery contract

- Files, API, schema, failure behaviour, tests, migration and rollback are in [docs/plan/F01.md](../plan/F01.md).
- Threats and controls SC-01…SC-23 are in [docs/plan/threat-model.md](../plan/threat-model.md).
- Risk owners and release blockers are in [docs/plan/risks.md](../plan/risks.md).

## Decision record

| Field | Value |
|---|---|
| Human decision | **Not yet made.** The owner records approve, amend or reject per D1–D8 in docs/state.md under "Owner approvals". |
| Evidence link | [docs/evidence/F01-A01.md](../evidence/F01-A01.md) |
| Date | — |
| Review triggers | A02 dependency review rejects the npm set (revisit D1). Keycloak version cannot support required checks (revisit D4/D6). F02 membership design (revisit D7). F05 jobs design (revisit D8). Any change to session or token storage (revisit D5/D6). |
