# Aegis foundation brief — F01 / A01

| Field | Value |
|---|---|
| Slice / backlog item | F01 / A01 "Approve architecture and threat model" |
| GitHub issues | F01 tracking **#33**; A01 = **#1**; A02 = **#3**. Verified by the Product Owner on 2026-12-05; agents did not query GitHub. |
| Requirement IDs | R01, R02, R03 (F01 subset); R04–R17 only where F01 must not preclude them |
| Base revision | `85f8858a57ac0643c086e87b566417c3396fd814` on branch `ccr-82fdc3d9-x4bdv3` (clean tree) |
| Date | 2026-12-05 |
| Status | **Product Owner decisions recorded 2026-12-05** (ADR-0001 Decision record, docs/state.md). Owner corrections applied. Anything not covered by those decisions remains **proposed**. A01 is **not yet accepted**. |
| Companion files | [F01.md](F01.md) · [threat-model.md](threat-model.md) · [risks.md](risks.md) · [ADR-0001](../decisions/ADR-0001-foundation-stack.md) · [operator-summary.md](operator-summary.md) · [A01-pr-draft.md](A01-pr-draft.md) · [evidence](../evidence/F01-A01.md) |

## 1. Confirmed rules (from the baseline documents)

Each rule cites its source. "C" IDs are planning labels for traceability, not new requirements.

| ID | Rule | Req | Source |
|---|---|---|---|
| C1 | Internet-facing, corporate employees only. Central Keycloak brokers Google Workspace. Unauthenticated API calls fail (401). | R01 | docs/product.md, docs/roadmap.md |
| C2 | **Submit permission is broad.** Any authenticated employee may select either customer and any project, without project membership. | R01 | docs/product.md R01 |
| C3 | **Read permission is narrow.** A requester sees their own tickets and the ones they participate in. B cannot discover A's ticket by ID, search, count, export, attachment or notification. | R03 | docs/product.md R03 |
| C3a | Submitting for a customer or project never confers read access to other tickets on it. "No automatic project-wide access." Assignment mappings confer no requester access. | R03, R04 | docs/product.md R04; docs/backlog.md A06 |
| C4 | Disabled employees lose access within an agreed revocation target. **The value is undecided.** | R01 | docs/product.md R01 |
| C5 | Team-dependent forms. The API rejects a category that is invalid for the chosen team. | R02 | docs/product.md R02 |
| C6 | Proposed stack: Go (Chi, pgx, sqlc), PostgreSQL, Vite React TypeScript, same-origin BFF. API and worker share one Go module. No cache, broker or mesh. River is evaluated in F05. The browser never holds identity tokens. | — | docs/roadmap.md |
| C7 | A disposable local OIDC provider with two seeded identities, using the same validation path as Keycloak. No test-login route or bypass flag. Real Keycloak runs in authorised staging before pilot. | R01 | docs/roadmap.md |
| C8 | Synthetic North/DevOps and South/Linux rows. Persist issuer + subject, ticket ID, the customer/project relation, team, owner, subject, version, created time and an audit event. The owner is derived from the session, and injected owner fields are rejected. | R02, R03 | docs/roadmap.md |
| C9 | POST/GET `/api/v1/tickets`, GET `/api/v1/tickets/{id}`. Anonymous → 401. An authenticated non-reader and an absent object get the **same 404**. | R01, R03 | docs/roadmap.md |
| C10 | Test invalid project pairing, retries, concurrent creation, logout and cross-user list isolation. A refresh retains the ticket. Side effects are disabled outside local capture. Rollback reverts the application against an additive schema. | R01–R03 | docs/roadmap.md |
| C11 | Target ASVS 5.0.0 Level 2, with no compliance claim. Apply the boundary controls and required failure tests in docs/security.md. | all | docs/security.md |
| C12 | Owner department, support group, assignee, level, priority and reporter are independent. Memberships carry grant provenance. Policies are versioned. Transitions lock or atomically compare the ticket version. Change, audit and outbox commit in one transaction. Store UTC and display IST. | R05–R13 | docs/roadmap.md |
| C13 | Layering: decode, then policy, then domain, then persistence. Centralised authorisation. Parameterised and scoped queries before pagination. Explicit transactions and deadlines. Expand/backfill/contract migrations. | — | backend/CLAUDE.md |
| C14 | CI stages Validate, Test and Verify are added as features land. GitHub protection is a human-owned control. | — | docs/operations.md |
| C15 | Browser: strict TS, accessible errors and focus, private data cleared on session change, no credentials or private bodies in local storage, no client-side permission assumptions. | R01, R03 | web/CLAUDE.md |

### 1.1 Submitting for any customer vs reading someone else's ticket

These are **two separate policy actions** and must never share a predicate.

| Action | Who may | Predicate in F01 | Grows in |
|---|---|---|---|
| `ticket.create` | Any active authenticated principal | Session is valid and the catalogue tuple is valid and active. **No membership check.** | F02 (department restrictions, if any, by ADR) |
| `ticket.read`, `ticket.list` (and later count, search, export, attachment, notification) | Principals in the ticket's *reader set* | Reader set = `{reporter}` | F02/A07 adds participants, watchers and PMs through a membership relation with provenance. F04 adds team-derived support access. |

Ways the two could be conflated. Each is covered by an F01 test ([F01.md §8](F01.md)), a review-checklist item, or a later-stage case (T-34, F02/F04):

- one `canAccess(project)` check used for both actions;
- lists filtered by "projects I submitted to";
- read access keyed on the customer, project or department columns;
- a project-scoped duplicate hint or uniqueness error;
- a global idempotency-key scope;
- an "employee" role that implies read access;
- a later assignment mapping that leaks requester access.

## 2. Assumptions and proposed outcomes

The outcomes below are **proposals** for the owner, not resolutions.

| ID | Assumption | Proposed outcome after specialist review |
|---|---|---|
| X1 | In F01 the only reader is the reporter. Unrelated engineers are denied like any non-reader. | **Kept.** The reader predicate lives in one policy function, shaped so that F02 participants are an addition rather than a rewrite. |
| X2 | Roadmap "owner" in F01 means the reporter. | **Kept, renamed.** The column is `reporter_principal_id`. `department_id` is the owning department (R13), which is never an access predicate in F01. |
| X3 | The catalogue is fixed seed data. | **Kept.** Seeds are a separate local/CI fixture and **never migrations**, so staging does not inherit fake rows. |
| X4 | Invalid pairing covers a wrong customer/project, an unmapped team or a wrong category. | **Narrowed.** Invalid means: (a) project not under customer, (b) category not mapped to department, or (c) unknown or inactive ID. A project without a support-group mapping is **not** an intake rejection. Per R06 it leaves a visible queue item and alerts the lead (F04). |
| X5 | Idempotency key scoped to the principal. | **Kept and strengthened.** The `Idempotency-Key` header is **required** on create. The key is unique per `(principal, key)`. |
| X6 | Sessions live in PostgreSQL. The BFF lives in the Go API binary. | **Kept.** |
| X7 | 15-minute revocation placeholder. | **Owner decision 2026-12-05: maximum revocation target is 15 min, with a 5-minute revalidation interval.** Mechanism in ADR-0001 D6 and F01.md §5.6. The upstream Google→Keycloak propagation is a pilot blocker (RISK-01). |
| X8 | Human numbers must not collide with Redmine IDs. | **Kept.** The UUID is the API identifier. `display_number` is separate. The Redmine ID goes in a separate `legacy_reference` column (F07). |
| X9 | Priority, environment, impact and P1 are out of F01. | **Kept.** They are added later as additive columns, with no speculative columns now. |
| X10 (new) | "Team" (R02, roadmap) and "department" (R05, R13) are the same entity. | Use `department` in the schema and API. The UI label is "Team". **Owner should confirm.** |
| X11 (new) | FIRST-SESSION's actors (watcher, engineer, on-call, stale reminder) exceed F01, which has two seeded identities. | In F01 an engineer is indistinguishable from any authenticated employee, so requester B covers the "unrelated engineer" denial. The other cases are planned for F02, F04 and F05 (F01.md §8.5). |

## 3. Scope

**In F01:**
- Keycloak-compatible login through the same-origin BFF, with revocable opaque sessions.
- A fixed synthetic catalogue.
- Create, list and detail of private tickets for the reporter only.
- An audit row for every state change.
- Additive migrations.
- An isolated local environment (PostgreSQL and a Keycloak container).
- CI Validate/Test/Verify jobs.
- Evidence files.

**Explicitly out of F01:**
- Participants, watchers and PMs (F02).
- Forms beyond the fixed catalogue, P1 (F03).
- Routing and on-call (F04).
- Lifecycle, clocks, jobs, email and Chat (F05).
- Transfer and reports (F06).
- Import (F07).
- Search, export, attachments and notification routes must **not exist** (route-inventory test).
- Outbox and worker processes.
- OpenShift manifests.

**In F01 but done by a human:** GitHub controls (docs/operations.md "GitHub controls to implement in F01"). A repository administrator configures branch and tag protection, required checks, independent review and security-owner review of sensitive paths. The A02 GATE proves them with a disposable PR (F01.md §8.1). Agents cannot configure GitHub.

**Additions beyond the roadmap's F01 list, which need explicit owner approval:**

| Addition | Reason |
|---|---|
| `GET /api/v1/catalogue` | R02 forms cannot render without it |
| `GET /api/v1/session` | Delivers the CSRF token and the idle-expiry time |
| `description` (optional plain text) | A one-line subject is not enough to describe a request. Plain text keeps markup risk out of F01. |
| `status` (`new` only) | Lets later lifecycle states (F05) be added without changing the contract |
| `display_number` / `reference` (prefix TBD) | People need a short reference for phone and chat. It is not used for lookup (ADR D3). |
| `Idempotency-Key` header, required | The roadmap requires retry-safe creation. Making the key required removes the ambiguity of "no key = no protection". |

## 4. Trust diagram

```
                 Google Workspace (IdP)
                        │ brokered (federation)                   ┌───────────────────────────────┐
                        ▼                                         │ Z3  Data zone (private net)   │
                 Keycloak realm  ◄─── back-channel TLS ───┐       │  PostgreSQL                   │
                 (staging/prod: central;                  │       │   roles: aegis_migrator (DDL) │
                  local/CI: pinned container + TLS)       │       │          aegis_app (DML only, │
                        ▲ front-channel redirects         │       │           audit INSERT only)  │
                        │ (code + PKCE, state, nonce)     │       └──────────────▲────────────────┘
 ┌──────────────┐  TLS  ┌───────────────┐   ┌─────────────┴──────────────────┐ │ pgx, explicit tx,
 │ Z0 Browser   │──────►│ Z1 Ingress     │──►│ Z2 Go binary "aegis serve"     │─┘ SET LOCAL principal
 │ SPA (React)  │       │ host allowlist │   │  ├ static SPA + CSP headers    │
 │ untrusted;   │◄──────│ size/rate/TLS  │◄──│  ├ BFF /auth/* (OIDC, session, │
 │ cookie only, │       └───────────────┘   │  │   CSRF) — holds tokens       │
 │ no tokens    │                            │  ├ API /api/v1/*: decode →     │
 └──────────────┘                            │  │   policy → domain → store    │
                                             │  └ logs (redacted)             │
                                             │  internal listener: /healthz,   │
                                             │   /readyz, /metrics (not routed │
                                             │   by ingress)                   │
                                             └────────────────────────────────┘
   "aegis migrate" job (aegis_migrator) ───────────────────────────────► PostgreSQL
   [F05] "aegis worker" (same module, own process, own DB role) ─────► PostgreSQL; email/Chat via local capture only
```

**Boundary crossings in F01:**

| Crossing | Credential | Trusted input |
|---|---|---|
| Z0→Z1→Z2 | Opaque `__Host-` session cookie plus a CSRF token on unsafe methods | Nothing from the browser is trusted beyond the opaque session ID |
| Z2→Keycloak | Confidential client (secret via secret reference; generated at bootstrap locally) | Signed ID token validated against the pinned issuer and JWKS |
| Z2→Z3 | `aegis_app` DB role, not the table owner | Constraints are the backstop for application validation |

## 5. Data ownership

| Data | Owner component | Personal data | Retention (proposed; owner to confirm) |
|---|---|---|---|
| Credentials, MFA, IdP session, account enablement | Keycloak / Google | yes | Outside Aegis |
| `principal` (issuer, subject, display name, email) | BFF | yes | Life of the account; offboarding policy TBD (RISK-09) |
| Pre-auth state (state, nonce, PKCE verifier, return path) | BFF | no | **Encrypted, integrity-protected `__Host-aegis_login` cookie, ≤ 5 min. No DB row** (avoids unauthenticated writes; threat-model A-22). Single use is enforced by a consumed-state hash row written only at callback, after the IdP redirect. |
| `session` (token hash, expiries, revocation, IdP `sid`, encrypted refresh token, encrypted ID token for logout hint) | BFF | **yes** (the ID token contains name and email) | Deleted ≤ 24 h after expiry. Opportunistic delete of the principal's expired rows at login in F01; a cleanup job in F05. |
| Catalogue (customer, project, department, category, mappings) | Catalogue module; seed in F01, admin in F02 | no | Retired with `active=false`, never deleted |
| `ticket` | Ticket domain | yes (free text) | TBD by owners (docs/product.md "Confirm retention") |
| `idempotency_record` | Ticket domain | no | 24 h proposed (purge job in F05) |
| `audit_event` (IDs only, no ticket text): **application audit of state changes** | Audit module; `aegis_app` has INSERT only | indirect | TBD. A separate restricted sink comes later (RISK-10) |
| Security events (denials, failures, abuse signals): **not** audit | `security` log stream → restricted security sink; rate-limited (F01.md §5.7) | **yes** (truncated client network and principal ID are personal data, RISK-09) | TBD by the security owner (RISK-10) |
| Browser memory: CSRF token, form state, pending Idempotency-Key | SPA | — | Cleared on logout, on a principal change or on 401 |

## 6. Failure modes

| Failure | Detection | Behaviour (fail closed) |
|---|---|---|
| Keycloak unreachable at login | Callback or discovery error | Generic login error page. No session is created. |
| Keycloak unreachable at revalidation | Transport error, 5xx or timeout on refresh | **Owner rule:** the session is served only while now < H_eff = `last_validated_at` + 15 min − (refresh timeout + max skew), re-checked after every attempt. Failed attempts never extend it. After that the session is revoked and returns 401. Retry backoff is 30 s and does not apply in the Expired state. Skewed replicas fail readiness. See F01.md §5.6. |
| Refresh rejected (`invalid_grant`), or the user is disabled | Refresh error | Session revoked → 401. The SPA clears its state and offers re-login. Revalidation is single-flight per session (a lease via compare-and-set). |
| A revalidation lease holder stalls beyond the lease and resumes after another replica refreshed | Its fenced write affects 0 rows | The stale outcome is discarded, including rotated tokens. It can never overwrite a newer session generation, clear another worker's lease or revoke a validly refreshed session. Only explicit logout and the kill switch are unfenced and keep precedence. A stale holder that detects `subject_mismatch` returns 401 for its own request and emits a critical event, without touching newer state (F01.md §5.6.1; owner Finding 1 and Final Decision 1). |
| Refresh response lost after Keycloak rotated the token | Next attempt gets `invalid_grant` | Session revoked and the user signs in again. This fail-closed outcome was **accepted by the owner on 2026-12-05** (RISK-24). |
| Emergency suspension (kill switch) | Operator command | Principal disabled, all sessions revoked, and re-login refused. In-flight refreshes cannot resurrect a session (F01.md §5.6). |
| Token ciphertext cannot be decrypted (key removed, tag mismatch, copied value) | Decrypt error | Session revoked (`token_unavailable`) → 401. Never falls back (F01.md §5.9). |
| Replica clock skew > 1 s | Skew guard against the PostgreSQL clock | Readiness fails and an alert fires; the replica serves nothing |
| Security telemetry sink unavailable | Drop counter | Requests proceed. Audit is unaffected because it is transactional and in the DB (F01.md §5.7–§5.8). |
| PostgreSQL unavailable or slow | Context deadline, lock_timeout | 503 problem+json with a generic body and a request_id. Writes roll back. Readiness probe fails. |
| A crash between ticket insert and commit | Transaction | Nothing persists, so there is no ticket without its audit row. A client retry with the same key creates it once. |
| Concurrent same-key creates | Unique index wait | One ticket. The others replay it, or get 409 `request_in_progress` once lock_timeout is reached. |
| Catalogue row deactivated mid-request | The create transaction reads the referenced catalogue rows `FOR SHARE` | Deactivation waits for the create, or the create sees `active=false` and returns 422 `inactive`. Replays of an already-created ticket are unaffected (F01.md §7). |
| Migration fails midway | Migrator exit code, dirty flag | Each migration runs in one transaction. The app refuses to start only if the schema is **below its minimum compatible version** or marked dirty or failed. A newer additive schema is accepted, so the N-1 app can run on schema N for rollback (F01.md §9). F01 needs no `CONCURRENTLY` indexes. |
| Bad deploy | Errors and probes | Redeploy the previous digest. The schema is additive (F01.md §9). |
| Log, trace or metric leakage | SC-17 canary | Blocks CI. |
| A route introduced that is not in the inventory | SC-02 | Blocks CI. |

## 7. Rejected alternatives (summary; detail in ADR-0001)

| Alternative | Why rejected (proposed) |
|---|---|
| Server-rendered Go templates with progressive enhancement. Strongest lower-complexity option (architecture-lead): one toolchain, no npm supply chain. | It would rewrite the recorded roadmap stack, web/CLAUDE.md and the `/api/v1` contract. UX is weaker for roster and dashboard work (R07, R16). The dominant risks are server-side either way. **Kept as the fallback** if npm supply-chain review fails in A02. |
| Sequential integer IDs in URLs | Enumerable, collide with Redmine import IDs and show volume. |
| Tokens in the browser (SPA as a public OIDC client) | Contradicts docs/roadmap.md ("browser independent of identity tokens"). Larger XSS impact. |
| Lightweight OIDC mock locally | Divergent validation path, and mocks skip PKCE, nonce, `iss`, key rotation and logout. Violates C7. |
| Plain-HTTP local issuer flag | A bypass flag in all but name. Local Keycloak uses bootstrap TLS instead. |
| Token introspection on every request | Couples availability and latency to Keycloak. |
| Atlas migrations | Commercial feature surface (paid-service question). goose is enough. |
| PostgreSQL RLS **enabled in F01** | Deferred, not rejected. The F01 predicate is one equality enforced by a single scoped query. F01 does the near-zero-cost prerequisites, and enablement is decided in the F02 ADR. *Security-lead dissent recorded* (threat-model.md §6). **Owner decision 2026-12-05: deferral accepted for F01 only. Mandatory F02 architecture review ARCH-REQ-F02-RLS** (ADR-0001 D7). |
| Outbox or River in F01 | No side effects in F01. Added later as additive work (F05). |
| Separate cache, broker or service mesh | Not required (docs/roadmap.md). |

## 8. Specialist work and reconciliation log

| Agent | Task | Result |
|---|---|---|
| architecture-lead (Opus, read-only) | Boundaries, schema, API, concurrency, stack challenge | Completed. The report is incorporated in F01.md and ADR-0001. |
| security-lead (Opus, read-only, independent) | Threats, abuse cases, egress, privilege changes, controls | Completed. Incorporated in threat-model.md and risks.md. |
| test-engineer (Sonnet, plan-only, no writes or execution) | Matrix for A/B, watcher, unrelated engineer, on-call handover, stale reminder | Completed. Reconciled into F01.md §8. It did not open FIRST-SESSION.md, state.md, web/ or deploy/ CLAUDE.md; gaps were checked by the lead. |
| review-lead, docs-editor | See [evidence](../evidence/F01-A01.md) | — |

Disagreements resolved by the lead (all **proposed**):

| Topic | Positions | Resolution |
|---|---|---|
| RLS | security: enable now. architecture: F02. | Prerequisites in F01, plus SC-20 "query as B" test. Decide in the F02 ADR. |
| SameSite | security: Strict. architecture: Lax. | `Strict` for the session cookie, because the SPA document is public and data comes via same-origin fetch. `Lax` for the short-lived pre-auth binding cookie. Verify in A03 Playwright. |
| Outbox | test-engineer: now. architecture: F05. | F05. The constraint is recorded now: rows hold IDs only. |
| Pairing errors | security: generic. architecture: specific codes. | Specific codes. The catalogue is readable by every authenticated user, so codes reveal nothing. Input values are never echoed. |
| Denied reads | security: audit row. architecture: log and counter. | Security log and counter only. Writing an audit row on every 404 is a write-amplification and DoS vector. The audit table records state and auth changes. |
| Timing oracle | security: n=200, blocking. test-engineer: nightly. | The blocking control is review of the single scoped query. A statistical probe runs as a non-blocking job (operations.md: flaky critical tests block). |
| Injected fields | 400 vs 422 | 400 `unknown_field`. A strict decoder also rejects duplicate keys and case variants. |
| Same key, different body | 409 vs 422 | 422 `idempotency_key_reused`. 409 is reserved for `request_in_progress`. |
