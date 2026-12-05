# Decision or slice brief — ADR-0001 Foundation stack and F01 platform choices

| ID | Date | Owner | Status | Base revision |
|---|---|---|---|---|
| ADR-0001 (backlog F01/A01; GitHub #1; F01 tracking #33) | 2026-12-05 | **Product Owner** (the session's human owner; name to be recorded by them) | **D1–D7 approved with corrections, 2026-12-05** (D7 for F01 only). **D8 approved, 2026-12-05** (second owner review): no background jobs or transactional outbox in F01; reconsider in F05. See the Decision record. | `85f8858a57ac0643c086e87b566417c3396fd814` (plan reviewed at `514dcec`) |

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
- **Gaps are expected (corrected per owner finding 2).** Any rolled-back transaction that consumed an identity value leaves a gap: validation, FK and CHECK failures after the insert, idempotency race losers, timeouts, deadlocks, cancellations and crashes. Values are unique and increasing in allocation order, but neither contiguous nor commit-ordered. They are never used for counting, reconciliation, ordering or pagination.
- **Residual risk:** the reference sequence lets B infer organisation-wide ticket volume, but nothing about A's ticket. This is low impact, but it is a count-inference question under R03, so **the owner must accept or reject it**. The alternative is random short codes, which cost collision retries and are harder to read over the phone.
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
| **Revalidate every R = 5 min (owner-approved) by refreshing with Keycloak**. The refresh token is stored server-side, **encrypted** with an app key held as a secret reference. Revalidation is **single-flight** per session (a lease via compare-and-set). A lease can expire while its holder still runs, so **every refresh-related write is fenced** by (`revalidation_lease_epoch`, `session_generation`). A stale holder can never overwrite a newer generation, clear another worker's lease or revoke a validly refreshed session. Logout, the kill switch and subject mismatch stay unfenced so that revocation keeps precedence (F01.md §5.6.1; owner Finding 1 on `90bf961`). `invalid_grant`, a subject mismatch or a disabled user revokes the session. **Transport errors or Keycloak 5xx are tolerated only while now < H_eff = `last_validated_at` + 15 min − (refresh timeout + max clock skew), re-checked after every attempt. Failed attempts never extend this** (owner rule). After that the session is revoked and returns 401. Full concurrency, rotation-failure, kill-switch and outage behaviour: F01.md §5.6. | **Owner-approved 2026-12-05:** R = 5 min, T = 15 min, encrypted refresh-token storage, grace measured from the last successful validation and never extended by failures. **Proposed, not owner-approved:** the H_eff margin and skew guard, the lease, fencing and backoff mechanics, and subject-mismatch handling (F01.md §5.6–§5.6.1). **Provisional until integration testing (owner, 2026-12-05):** the refresh timeout, skew bound, lease length, backoff and poll interval. Fails closed within the target on any replica within the skew bound. A Keycloak outage longer than the grace period logs users out. |
| Emergency revocation (kill switch) | **Mandatory (owner decision).** **Design approved by the owner on 2026-12-05** (F01.md §5.6): suspend the principal, revoke all its sessions, and block re-login until an explicit, audited reinstatement. It is an operator subcommand with no HTTP endpoint, audited with the operator as actor, and run under the least-privilege `aegis_admin` role (approved in principle; exact grants confirmed by T-40 in A03). |
| OIDC back-channel logout | Near-instant, but a lost push fails open and it adds an inbound endpoint. Store `idp_sid` now. **Owner decision: evaluate before production** (RISK-22). |
| Introspection on every request | Rejected (availability coupling). |

- **Gap outside Aegis:** suspending a user in Google Workspace may not end the brokered Keycloak user or SSO session. The end-to-end target needs Keycloak-side sync, an SSO max lifetime no longer than the target, or an offboarding runbook. This is a **pilot blocker (RISK-01), owned by the identity administrator**.
- **Owner decision:** maximum revocation target T = 15 min and revalidation interval R = 5 min.
- **Proposed (lead):** allow configuring R and T lower but never higher. Startup refuses R > 5 min, T > 15 min or R ≥ T (SC-26, T-44). Google Workspace suspension propagation through Keycloak **must be tested end to end before pilot** (RISK-01).
- **Emergency session revocation (kill switch) is mandatory** (owner decision).
- **Trust-boundary note:** storing encrypted refresh tokens in PostgreSQL is a new sensitive asset. **The owner approved it on 2026-12-05.** Storing the encrypted ID token for the logout hint (`id_token_ciphertext`, which contains personal data) was **approved by the owner on 2026-12-05, subject to documented encryption-key management and retention**. That documentation is F01.md §5.9 (SC-27, T-50); it needs owner and security-owner confirmation before A03 merges (RISK-14).

### D7 Authorisation enforcement — **recommend: central policy + single scoped query; RLS prerequisites now, decision in F02**

- One policy module returns either an action decision (`ticket.create`) or a read scope predicate (`ticket.read`/`ticket.list`). Detail and list both use the same predicate.
- F01 prerequisites, at near-zero cost:
  - the app role is not the table owner;
  - every request runs in an explicit transaction;
  - `SET LOCAL aegis.principal_id` is set per transaction.
- Compensating test SC-20: run every sqlc read query as B against A's data and expect zero rows.
- **Security-lead dissent:** enable narrow RLS on `ticket` in F01, because retrofitting costs more later.
- **Lead position:** enabling RLS in F02 is an additive, non-destructive migration once the prerequisites exist. Deciding it together with the membership model avoids drift between SQL and Go policy. **Owner decides.**
- **Owner decision (2026-12-05):** RLS deferral is accepted **for F01 only**, with SC-20 as the compensating control. **ARCH-REQ-F02-RLS:**
  - Before the F02 multi-team permission model (A05–A08) is finalised, architecture-lead and security-lead must review RLS against the membership model.
  - The outcome is recorded in a new ADR and approved by the owner before any F02 permission-model coding.
  - The security-lead dissent above is preserved as input to that review.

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

**Human decision:** recorded 2026-12-05 by the Product Owner, the human owner of this session, after an independent architectural review of commit `514dcec`. Agents recorded the decision; they did not make it.

| Decision | Outcome |
|---|---|
| D1 stack | **Approved.** Go, same-origin BFF, embedded React/Vite/TypeScript frontend, PostgreSQL. |
| D2 data access and migrations | **Approved.** pgx, sqlc, goose. Correction: PostgreSQL has no `bytea(32)`; use `bytea` with an explicit `octet_length` CHECK. |
| D3 identifiers | **Approved.** UUID identifiers, human-readable ticket references, `reporter_principal_id`. Correction: sequence gaps occur on any rolled-back transaction. |
| D4 local OIDC | **Approved.** Containerised Keycloak with local TLS. |
| D5 session | **Approved.** Opaque server-side session; idle 30 min, absolute 12 h. |
| D6 revocation | **Approved.** Revalidation every 5 min. Maximum revocation target 15 min. Encrypted server-side refresh-token storage. Mandatory emergency revocation. The grace period is calculated from the last successful identity validation, and failed refreshes never extend it. Back-channel logout to be evaluated before production. Google suspension propagation through Keycloak to be tested end to end before pilot. Concurrent behaviour must be defined; see F01.md §5.6. |
| D7 authorisation | **Approved for F01 only:** RLS deferral with SC-20. **ARCH-REQ-F02-RLS** created. |
| Also approved | Department-based routing (X10), idempotency keys (X5), and unmapped projects accepted into a visible queue (X4) |
| D8 jobs and outbox | **Approved 2026-12-05** (second owner review, of `90bf961`): outbox deferred; no jobs in F01 |
| F01 API contract | **Approved 2026-12-05:** the status and error contract including precedence (F01.md §5, §6), `GET /api/v1/catalogue`, `GET /api/v1/session`, and the ticket `description` and `status` fields |
| Emergency revocation | **Approved 2026-12-05:** the principal-suspension design, blocking re-login until explicit reinstatement, and the least-privilege `aegis_admin` role **in principle** |
| RISK-24 | **Accepted 2026-12-05:** re-authentication is required following a lost rotated refresh-token response |
| ID-token storage | **Approved 2026-12-05, subject to** documented encryption-key management and retention (F01.md §5.9) |
| Operational values | **Provisional until integration testing** (refresh timeout, skew, lease, backoff, poll interval, telemetry budgets, purge interval, DB timeouts) |

**Additional owner findings, all applied** (see `docs/evidence/F01-A01-review-findings.md` §5):
1. bytea length constraint.
2. Sequence gaps.
3. Concurrent revalidation, rotation-failure and outage behaviour.
4. Rate-limited security telemetry.
5. Separation of audit events and security events.
6. Issue mapping: A01 = #1, A02 = #3, F01 tracking = #33.

**Second owner review (2026-12-05, of `90bf961`).** The six earlier findings were accepted as addressed. The planning package has **conditional approval**, subject to three further findings, all applied in this PR (see `docs/evidence/F01-A01-review-findings.md` §9–§10):
1. **Refresh lease race:** fencing semantics for every refresh-related mutation, plus deterministic tests T-45–T-49 (F01.md §5.6.1; security-lead review in findings §10).
2. **GitHub protection bootstrap:** pre-A02 governance separated from controls that can only be activated and verified during A02 ([github-governance.md](../plan/github-governance.md)). No settings were changed by agents.
3. **Workflow scope:** proposal [TOOL-001](../proposals/TOOL-001-issue-scoped-workflows.md) for `/sd-build F01 A02`-style commands. `.claude` is not changed in this PR.

**Owner re-review of `9fb8430` (2026-12-05).**

| Item | Outcome |
|---|---|
| Foundation architecture | **Accepted in principle.** A01 is not yet accepted; that awaits the owner's final confirmation. |
| Finding 2: GitHub governance (github-governance.md) | **Accepted** |
| Finding 3: TOOL-001 | **Accepted as a proposal.** To be implemented through a separate tooling PR after A01. |
| S-10 and S-11 corrections | Independently verified by the owner |
| Final Decision 1: `subject_mismatch` | **The proposed unfenced exception is rejected.** Every refresh-derived mutation enforces the current lease epoch and session generation. A current holder that detects a mismatch revokes and emits a critical event. A stale holder returns 401 for its own request and emits a critical event, and it never clears a newer lease or overwrites or revokes newer state. Only explicit logout and emergency principal suspension keep unconditional revocation precedence. Applied in F01.md §5.6.1 (M4, M7, I2, I3), threat-model A-28 and T-47. |
| Final Decision 2: token retention | **§5.9 encryption and key management accepted.** The absolute five-minute cleanup claim is withdrawn. The purge interval is an operational target with a 2S skew margin. Startup reconciliation, failure handling, overdue monitoring and alerting are documented. Cryptographic erasure is claimed only once every retained key copy is destroyed. Applied in F01.md §5.9 and T-50. |
| Issue mapping | A01 = #1, A02 = #3, **A03 = #2**, **A04 = #4**, F01 = #33. Verified by the owner. |

**Still not explicitly covered by an owner decision.** These remain proposed:
- the residual volume inference from references (RISK-11, needed before the A04 contract freeze);
- the exact `aegis_admin` grants (approved in principle);
- named humans for the risk-owner roles and an independent human reviewer. The approval count is decided: see the final acceptance below and github-governance.md §2a.

| Field | Value |
|---|---|
| Evidence | [docs/evidence/F01-A01.md](../evidence/F01-A01.md), [review findings](../evidence/F01-A01-review-findings.md) |
| A01 acceptance | **Accepted by the Product Owner, 2026-12-05,** at `ac03752`; PR #41 merged as `4b65aa8`. See docs/state.md. |

**Final owner acceptance (2026-12-05, of `ac037529b3dbfeaf8580b589b67b3c91199df142`).** The Product Owner formally accepted the A01 architecture planning package; all findings are resolved. Accepted decisions are not reopened without material new evidence. **D8 is approved** (no background jobs or transactional outbox in F01; reconsider during F05); an earlier wording here that called D8 proposed was corrected by the owner on 2026-12-05. The owner also adopted the interim single-maintainer governance model (github-governance.md §2a) and authorised the TOOL-001 implementation PR.

**Review triggers:**
- The A02 dependency review rejects the npm set (revisit D1).
- The Keycloak version cannot support the required checks (revisit D4/D6).
- **ARCH-REQ-F02-RLS** comes due (revisit D7).
- F05 jobs design (revisit D8).
- Any change to session or token storage, or to the encryption-key design (revisit D5/D6).
- Integration testing changes a provisional operational value (record it; revisit D6 if a bound is affected).
- The back-channel logout evaluation before production (revisit D6).
