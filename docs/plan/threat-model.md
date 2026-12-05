# F01 threat model

**Status:** analysis by security-lead. The owner decisions of 2026-12-05 are recorded alongside it, and the original positions, including the dissent, are preserved unchanged.

| Field | Value |
|---|---|
| Source | Independent security-lead analysis (read-only, 2026-12-05), reconciled by the lead |
| Base | `85f8858` |
| Requirements | R01–R03. Later requirements appear only where an F01 choice constrains them. |
| Standard | Target OWASP ASVS 5.0.0 Level 2 (docs/security.md). **No compliance claim.** ASVS chapters are cited by name. Requirement numbers will be mapped against the 5.0.0 text during A02. |

## 1. Threats by boundary

| Boundary | Threat (precondition → impact) | Mitigation | Regression | Stage |
|---|---|---|---|---|
| Browser → ingress | Attacker-controlled `Host` poisons redirect URIs or links. Huge or slow bodies cause DoS. Accidental `net/http/pprof` exposes heap dumps containing ticket text. | Host allowlist (ingress and app). Public origin comes from config only. `MaxBytesReader` and header limits. Explicit server timeouts. Chi router only, never `DefaultServeMux`. Minimal `/healthz`. | SC-01–SC-03 | A02; TLS and rate limits on real ingress before pilot |
| Keycloak → BFF | Forged or misdirected ID token, code injection, IdP mix-up or response replay → impersonation | Pinned issuer metadata. Code + PKCE S256. Single-use state and nonce bound to a pre-auth cookie, ≤ 5 min. `iss`/`aud`/`azp`/`exp` checks. Alg allowlist (no `none`/HS*). JWKS from the issuer only; ignore `jku`/`x5u`. Exact redirect URIs. `iss` response parameter. | SC-05, SC-06, T-04 | A03; MFA configured in Keycloak before pilot |
| Browser session | Theft, fixation, CSRF or replay → account takeover | 256-bit token stored hashed. Rotated on login. `__Host-`, Secure, HttpOnly, SameSite=Strict. CSRF synchronizer token plus Origin/`Sec-Fetch-Site` plus JSON content type. Idle and absolute expiry on the server. Logout is a top-level form POST carrying a CSRF field. | SC-07–SC-09, T-05–T-08 | A03 |
| Object access | Read check missing, or confused with the submit check → B reads A's ticket | One policy module. A single scoped query shared by detail and list (later also count, export and attachments). Response DTOs. Identical 404. | SC-12–SC-15, SC-20 | A04 |
| Rich content | Hostile subject → stored XSS | Plain text only. React escaping. No `dangerouslySetInnerHTML`. Strict CSP. | Subject `<img src=x onerror=alert(1)>` renders literally (E2E) | A04; markup in A11; formula cells in A24 |
| Files | *(F03)* A URL scheme that skips authorisation | F01 constraint: no file routes. Later: private random keys, download streamed through the BFF with a per-request check (or a ≤ 60 s signed URL issued after the check), quarantine with unknown → deny | A12 | F03 |
| Worker | *(F05)* A stale job sends content to a revoked recipient | F01 constraint: outbox and job rows hold IDs only. Recheck grants and state when the job runs. Separate DB role. | T-33, T-38 | F05 |
| Operations | Subject, cookie, token or code in logs, traces, the PostgreSQL log or error bodies. Health or metrics exposed publicly. | Health, readiness and metrics on an internal listener only. Allowlisted log fields. Bodies never logged. Redact Cookie, Set-Cookie, Authorization, `code`, `state`. **Never log `PgError.Detail`** ("Failing row contains …"). No query-argument capture in traces. No user or ticket labels in metrics. PostgreSQL `log_statement=none`. Audit insert-only for `aegis_app`. | SC-17 canary | A02/A04 |

## 2. Abuse cases

| # | Abuse case | Control | Regression (stage) |
|---|---|---|---|
| A-01 | ID enumeration | UUIDv4 path IDs plus identical 404 | B sweeps 1,000 IDs, all byte-identical 404s (A04) |
| A-02 | Existence oracle via status, body, headers or timing | One query `WHERE id=$1 AND <scope>`. Fixed problem body. No ETag on 404. Malformed ID gives the same 404. | T-18, plus a non-blocking timing probe (A04) |
| A-03 | Oracle in list totals | No totals. Scope applied before keyset pagination. | T-19 (A04) |
| A-04 | IDOR on GET | Server-side scope only | T-18, T-23 (A04) |
| A-05 | Mass assignment (`reporter`, `owner`, `id`, `version`, `created_at`, case variants, duplicate keys) | Strict decoder that rejects unknown, duplicate and case-variant keys. Reporter taken from the session. | T-15 (A04) |
| A-06 | Idempotency key collision or replay across users | Unique `(principal_id, key)`. Replay goes back through the read scope. | T-25, T-26 (A04) |
| A-07 | CSRF on POST | See session row above | T-06 (A03) |
| A-08 | Login CSRF | State bound to the pre-auth cookie | T-04 (A03) |
| A-09 | Session fixation | Rotate on login | T-07 (A03) |
| A-10 | Open redirect via `return_to` | Relative allowlist. Reject `//`, `/\`, schemes and encoded variants. | SC-11 (A03) |
| A-11 | Code injection or IdP mix-up | PKCE, single issuer, `iss` parameter check | T-04 (A03) |
| A-12 | Token or nonce replay | Atomic consume | T-04 (A03) |
| A-13 | Wrong audience or issuer | `aud`/`azp`/`iss` checks | T-04 (A03) |
| A-14 | Replay after logout or expiry | Server-side revoke. RP-initiated logout. | T-05, T-08 (A03) |
| A-15 | Private JSON cached by a proxy or browser; Back button after logout | `no-store` and `Vary: Cookie`. `Clear-Site-Data` on logout. SPA revalidates on `pageshow`. | T-05 (A03) |
| A-16 | Stale SPA state across a user switch | Clear the query cache on 401 or principal change. No persistent cache. Broadcast logout across tabs. | T-23b, SC-19 |
| A-17 | Subject in logs or traces | Operations row | SC-17 |
| A-18 | Oversized payload | 64 KiB body limit; subject ≤ 200 and description ≤ 10 000 code points | T-16, SC-03 |
| A-19 | Host header abuse | Allowlist | SC-01 |
| A-20 | Clickjacking | `frame-ancestors 'none'` | SC-04 |
| A-21 | Anonymous route probing | Authentication before routing on `/api/*` | T-01 |
| A-22 | Unauthenticated write amplification via `/auth/login` or `/auth/callback` (found by review-lead) | Pre-auth state lives in an encrypted, authenticated cookie, so there is no DB row at login. The consumed-state row is written only after a successful code exchange. Rate limiting of `/auth/*` is an ingress control, specified with the real ingress (RISK-15). | T-41 (A03) |
| A-23 | Log injection or forgery through attacker-supplied IDs or `X-Request-ID` | `request_id` is generated by the server and never trusted from input. Logged IDs are length-limited and escaped. | SC-17 / T-29 review (A04) |
| A-24 | Revalidation race or IdP outage causing mass logout, or a fail-open grace period | Single-flight lease via compare-and-set, **fenced** by (epoch, generation) so that a stale holder cannot write (A-28). `invalid_grant` revokes. Transport errors are tolerated only while now < H_eff (15 min minus refresh timeout and maximum skew), re-checked after every attempt. Failed attempts never extend this (owner rule). Backoff is kept separate from the lease. Expired-state requests wait for the lease, then are revoked if not validated. Skew guard on readiness (F01.md §5.6; revised after security-lead H-1). | T-09b–T-09e, T-44 (A03) |
| A-25 | Refresh-token theft and reuse, or a lost rotation response | Rotation with reuse detection. Reuse → revoke plus `session.refresh_reuse_suspected`. A lost response → revoke and re-login, a fail-closed outcome **accepted by the owner on 2026-12-05** (RISK-24). The refreshed ID token must match the session's `iss`/`sub`/`aud`. No `offline_access`. | T-09d (A03) |
| A-26 | Telemetry flooding: an attacker generates denials to exhaust the log sink or hide activity, or spoofs forwarding headers | Separate anonymous, authenticated and critical budgets. Critical events are never suppressed. Per-key buckets with summaries that carry `object_refs`. Overflow is summarised, never dropped silently. `client_net` comes from the socket peer unless behind a configured trusted proxy. Complete counters. Sink failure never blocks requests (revised after security-lead M-1). | T-42 (A03/A04) |
| A-27 | Kill switch bypassed by an in-flight refresh or immediate re-login | Every token write requires `revoked_at IS NULL` and the current fence. Emergency revocation is **unfenced**, so no holder can block it, and a trigger makes revocation terminal. Suspension disables the principal, and the callback reads the principal `FOR SHARE` and refuses disabled principals (security-lead H-2). | T-09(b)–(d), T-47 (A03) |
| A-28 | Stale revalidation lease holder: a worker pauses beyond the lease (GC, CPU starvation, network delay, VM freeze), resumes after another replica has claimed or refreshed, and then overwrites a newer session generation, clears or shortens the other worker's lease, sets a backoff, or revokes a session that was validly refreshed (owner Finding 1, 2026-12-05) | Fencing token (`revalidation_lease_epoch`, `session_generation`) on **every** refresh-related write: success, timeout, transport failure, 5xx, `invalid_grant`, lease release and window expiry. A stale write affects 0 rows and is discarded, including its rotated tokens. The claim reads the token and the fence in one statement. Each fence is single-use, and M2 cannot commit past H_eff of its own validation. A decrypt-failure revocation (M8) is fully fenced (security-lead S-8). Only explicit logout and emergency principal suspension stay unfenced, so they keep precedence. `subject_mismatch` is **fenced** like every other refresh outcome (owner Final Decision 1, which rejected the proposed exception): a current holder revokes; a stale holder returns 401 for its own request and emits the critical event `session.subject_mismatch`, without touching newer state. Refresh statements never lock `principal`. Invariants I1–I6 and locking rules in F01.md §5.6.1; reviewed by security-lead (S-1 to S-7). | T-45–T-50 (A03) |
| A-29 | Token ciphertexts or the encryption key are exposed through the DB, a backup, logs or a copied ciphertext (RISK-14) | AES-256-GCM with associated data bound to the row, column and key ID. Key from a secret reference, never stored with the data. Key ring with rotation and immediate removal on compromise. Ciphertexts nulled on every revocation, purged after passive expiry (an operational target, with startup reconciliation and overdue monitoring). Key removal crypto-shreds leftovers only once every retained key copy is destroyed. F01.md §5.9 (owner Final Decision 2). | T-50 (A03) |

## 3. Submit for any customer vs read someone else's ticket

See [foundation.md §1.1](foundation.md). Key tests:

| Control | Test |
|---|---|
| Separate policy actions | SC-14 / T-21 |
| Single reader predicate | SC-13, SC-20 |
| No project-scoped duplicate hints | Review checklist |
| Per-principal idempotency | T-25 |

## 4. Data egress in F01

| Path | Control | Evidence |
|---|---|---|
| API responses | Allowlisted DTOs. Reporter shown by display name only, never issuer/subject or email. `no-store`. | Golden contract test |
| Error bodies | Problem body with a stable code only | T-28 fault injection |
| Application logs | Allowlist and redaction. No bodies. No `PgError.Detail`. | SC-17 |
| PostgreSQL server log | `log_statement=none`. Parameters not logged on error. CI logs scanned before upload. | SC-17 |
| Traces and metrics | No arguments. IDs only. No identifier labels. | SC-17 and label lint |
| Audit table | Event, IDs, actor, request ID and time. **No subject text.** Insert-only. | T-40 |
| Security event stream and sink | Fields allowlisted (F01.md §5.7). Truncated network and principal ID are personal data. `session_ref` is a keyed HMAC. No ticket text, tokens or raw input. Restricted sink (RISK-10). | T-29 (security stream included), T-42 |
| Browser storage | No tokens or bodies in storage. No service worker. | SC-19 |
| Email, Chat, webhooks | None in F01. No dialer configured. Egress denied. | SC-23, T-30 |
| CI artifacts and Playwright traces | Synthetic data only. Short retention. Not public. | Workflow settings |

## 5. Privilege changes — required traces

**T1, anonymous request.**
- Path: ingress host check → session middleware → 401 problem body, with the cookie cleared and no redirect.
- This happens before routing, so routes and IDs can't be probed.
- The SPA shell is public and holds no data.

**T2, valid B requests A's ticket.**
- `GET /tickets/{A}` → scoped query → 0 rows → the same 404 as an absent ID. The security log and a counter record it; no audit row is written.
- List shows B's tickets only, with no count.
- POST using A's key string gives B a new ticket of B's own.
- No search, export, attachment or notification routes exist.

**T3, revoked watcher (F02/A07, dispatch in F05).**
- Ways W could keep access:
  - grants cached in the session;
  - SPA or proxy cache;
  - queued jobs carrying rendered content;
  - file URLs issued earlier;
  - exports;
  - a search index.
- What F01 does about it:
  - authorisation is evaluated per request from the DB, never from claims or snapshots;
  - the reader predicate can absorb a `membership(ticket, principal, role, provenance, revoked_at)` relation without changing callers;
  - outbox and jobs carry IDs only;
  - responses are `no-store`.

**T4, engineer after transfer (F06/A21).**
- Ways D could keep access:
  - access derived from a denormalised team column, or from "owner" mistaken for the reporter;
  - no grant provenance;
  - a race between transfer and read;
  - in-flight jobs addressed to D.
- What F01 does about it:
  - the reporter is named `reporter_principal_id`;
  - `department_id` is never an access predicate;
  - a `version` column supports compare-and-set;
  - access is recomputed from current state.

**Logout, expiry and IdP disable (C4).** See ADR-0001 D6. Mechanism: periodic refresh revalidation plus a kill switch, with optional back-channel logout. **Upstream gap:** a Google suspension may not end the brokered Keycloak session. This is a pilot blocker (RISK-01).

## 6. Positions and the lead's reconciliation

| Topic | Security-lead | Architecture-lead | Lead proposal |
|---|---|---|---|
| PostgreSQL RLS (**owner 2026-12-05: deferral accepted for F01 only; ARCH-REQ-F02-RLS created; this dissent is preserved as input**) | **Enable now, narrowly.** Conditions: app role is not owner, `FORCE ROW LEVEL SECURITY`, `SET LOCAL` principal, deny when unset, separate system role. | Later (F02). Prerequisites now. | Prerequisites in F01, plus SC-20. Decide in the F02 ADR with memberships. **Security-lead dissent is recorded here for the owner.** |
| Local OIDC | Real Keycloak container pinned by digest. Negative token tests in `_test.go`. Release refuses a local issuer. | Same, plus local TLS | Agreed (ADR-0001 D4) |
| Identifiers | Opaque UUIDv4. Display number separate and outside the Redmine range. Global sequence leaks volume, which needs an owner decision. | Same | Agreed (ADR-0001 D3). **Owner approved UUIDs plus human-readable references on 2026-12-05.** Explicit acceptance of the volume-inference residual (RISK-11) is still to be confirmed. |
| SameSite | Strict (pre-auth Lax) | Lax | Strict (ADR-0001 D5) |
| Denial audit | Audit event | Log and counter | Security log and counter (see foundation.md §8) |

## 7. Testable controls

| ID | Control | Req | ASVS 5.0.0 chapter | Test | Stage |
|---|---|---|---|---|---|
| SC-01 | Host allowlist; origin from config | R01 | V13 Configuration; V4 API and Web Service | PG | A02 |
| SC-02 | Route inventory; no debug or test routes; minimal health endpoint | R01 | V13 | PG | A02 |
| SC-03 | Body, field and header limits; timeouts | R01, R02 | V4; V2 Validation and Business Logic | PG | A02/A04 |
| SC-04 | CSP, frame-ancestors, nosniff, no-store, Vary | R03 | V3 Web Frontend Security | PG + E2E | A02 |
| SC-05 | Code + PKCE, state, nonce, exact redirect | R01 | V10 OAuth and OIDC | PG + E2E | A03 |
| SC-06 | ID token `iss`/`aud`/`azp`/`exp`/alg/signature | R01 | V9 Self-contained Tokens; V10 | U | A03 |
| SC-07 | Session randomness, hashing, rotation, cookie attributes | R01 | V7 Session Management | PG | A03 |
| SC-08 | CSRF token, Origin check, JSON content type | R01, R03 | V3; V4 | PG | A03 |
| SC-09 | Idle and absolute expiry; logout revokes server-side; RP logout | R01 | V7 | PG + E2E | A03 |
| SC-10 | Revalidation every R = 5 min, cutoff at T = 15 min (H_eff); fenced revalidation lease (F01.md §5.6.1); mandatory kill switch with principal suspension | R01 | V7; V6 Authentication | PG | A03 |
| SC-11 | `return_to` allowlist | R01 | V10; V3 | U | A03 |
| SC-12 | Identical 404 | R03 | V8 Authorization | PG | A04 |
| SC-13 | Scope before pagination; no totals | R03 | V8 | PG | A04 |
| SC-14 | Submit ≠ read; two-user matrix | R01, R03 | V8 | PG + E2E | A04 |
| SC-15 | Reject unknown or injected fields; reporter from session | R03 | V2; V15 Secure Coding and Architecture | PG | A04 |
| SC-16 | Catalogue tuple validation | R02 | V2 | PG | A04 |
| SC-17 | Canary absent from logs, traces, PostgreSQL log, metrics and errors | R03 | V16 Security Logging and Error Handling; V14 Data Protection | PG | A02 harness / A04 |
| SC-18 | Per-principal idempotency; concurrent creation | R03 | V2; V15 | PG (`-race`) | A04 |
| SC-19 | SPA storage and cache hygiene | R03 | V3; V14 | E2E | A04 |
| SC-20 | RLS-compensating "query as B" | R03 | V8 | PG | A04 |
| SC-21 | Audit in the same transaction; insert-only; no ticket text | R01, R03 | V16 | PG | A03/A04 |
| SC-22 | Release refuses a local or non-https issuer | R01 | V13 | U | A03 |
| SC-23 | Side effects disabled; egress denied | R03 | V13 | U + PG | A02 |
| SC-24 | Structured, rate-limited security telemetry for denied and failed access (owner finding 4; F01.md §5.7) | R01, R03 | V16 Security Logging and Error Handling | PG | A02 harness; A03/A04 |
| SC-25 | Application audit events kept separate from security events (owner finding 5; F01.md §5.8) | R01, R03, R04 | V16 | PG | A03/A04 |
| SC-26 | Session parameters bounded at startup (R ≤ 5 min, T ≤ 15 min, R < T, refresh timeout ≥ S, L ≥ refresh timeout + 2S + write budget); replica clock-skew guard | R01 | V13 | U + PG | A03 |
| SC-27 | Token encryption key management and ciphertext retention (owner decision 2026-12-05; F01.md §5.9) | R01 | V11 Cryptography; V14 Data Protection | U + PG | A03 |

## 8. Supply chain, CI and agent risks (for A02)

- **Dependency integrity:**
  - `go.sum` with `-mod=readonly` and govulncheck.
  - `npm ci --ignore-scripts`, with any install script reviewed.
  - Images and GitHub Actions pinned by digest or SHA.
  - Every new dependency, scanners included, gets a purpose, licence, maintenance and vulnerability review (CLAUDE.md).
- **CI:**
  - Triggered by `pull_request` only. Read-only `GITHUB_TOKEN`.
  - **F01 needs no CI secrets.**
  - No self-hosted runners for fork PRs.
  - Changes to `.github/` and `.claude/` need code-owner review.
  - The protection bootstrap order (Phase 0 before A02, activation in A02, verification after merge) is in [github-governance.md](github-governance.md). Until Phase 1 is complete, required checks are not enforced, so A02 itself relies on administrator review (RISK-05a/b).
- **Agents:**
  - Sonnet writer agents have Bash.
  - The repo has no `.claude/settings.json` deny list (observed by security-lead; recorded as a finding, not changed).
  - Isolation therefore depends on the harness and container. Run writers in credential-free containers with independently restricted egress (docs/security.md "Human controls").
  - No `npm install` or `go get` of unreviewed packages.
  - Treat dependency READMEs, logs and test output as potential prompt injection.
  - `scripts/check_kit.py` checks structure only and is not a security control.

## 9. Audit events vs security events, and telemetry (owner findings 4 and 5)

- **Application audit** records state changes authoritatively: transactional, complete, never rate-limited, and with INSERT-only access for the app.
- **Security events** record denials, failures and abuse signals for detection: a separate stream and sink, rate-limited with suppression summaries, complete counters, and never blocking.
- Denied reads produce security events and **no** audit rows.
- The full contract is in F01.md §5.7–§5.8, with controls SC-24 and SC-25 and tests T-42 and T-43.
- The denied-vs-absent distinction is deliberately **not** computed at request time, so that no timing oracle is created (SC-12).

