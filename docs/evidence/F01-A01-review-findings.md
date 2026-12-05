# F01 / A01 — specialist and review findings record

Base `85f8858` · 2026-12-05.

This record keeps every finding raised by the agents during the A01 planning session, with how the lead handled each one, so the owner can audit the reconciliation. These are agent findings. **None of them is an approval.**

## 1. Where each specialist report was incorporated

| Agent | Report content | Incorporated into |
|---|---|---|
| architecture-lead (read-only) | Boundaries, schema constraints, ticket ID strategy, API contract, concurrency model, migrations, success and failure traces, stack challenge, open risks | foundation.md §2, §4–§7; F01.md §4–§9; ADR-0001 D1–D4, D7, D8 |
| security-lead (read-only, independent) | Threats by boundary, abuse cases A-01–A-21, egress paths, the four mandatory traces, positions, controls SC-01–SC-23, release blockers, supply-chain risks | threat-model.md (all sections); risks.md; ADR-0001 D5–D7 |
| test-engineer (plan-only) | Matrix T-01–T-40: A/B, watcher, unrelated engineer, on-call handover, stale reminder, F01 negatives | F01.md §8 (renumbered and reconciled; later-stage cases in §8.5) |
| docs-editor | Operator-summary draft | operator-summary.md |

### Specialist challenges to the baseline that changed the plan

| Source | Finding | Disposition |
|---|---|---|
| architecture-lead | X4 was partly wrong. Per R06, a missing project mapping produces a queue item and an alert, not an intake rejection. | Accepted (foundation.md X4) |
| architecture-lead | C9 lacks a catalogue endpoint, without which the R02 forms cannot render | Accepted, and listed for owner approval (foundation.md §3) |
| architecture-lead | The FIRST-SESSION roster exceeds F01's two seeded identities | Accepted (X11; F01.md §8.5) |
| architecture-lead | Synthetic rows must not go into migrations | Accepted (F01.md §3, §9) |
| architecture-lead | Strongest reason to reject the stack: the SPA adds supply-chain and contract cost while the main risks sit on the server. Lower-complexity alternative: server-rendered Go. | Recorded. The stack is kept, with server-rendered Go as the fallback (ADR D1) |
| architecture-lead | sqlc cannot express dynamic report queries | Accepted. Deferred to an F06 ADR (ADR D2) |
| security-lead | The `owner` name invites confusion with the owning department in F06 | Accepted (X2, RISK-04) |
| security-lead | Google suspension does not reach Keycloak (BLOCK-P1) | Accepted as RISK-01, a pilot blocker |
| security-lead | Never log `PgError.Detail`, because it contains row values | Accepted (threat-model §1, SC-17) |
| security-lead | The repo has no `.claude/settings.json` deny list, so isolation depends on the harness | Recorded as a finding (RISK-06). `.claude` was not modified. |
| security-lead | Enable PostgreSQL RLS now | **Not adopted. Recorded as a dissent** (threat-model §6, RISK-12). The owner decides. |
| security-lead | Write an audit row for every denied read | Not adopted. A security log and counter are used instead, to avoid write amplification (foundation.md §8) |
| test-engineer | Wanted an outbox in the same transaction now | Deferred to F05. Constraint recorded (ADR D8) |
| test-engineer | Timing-oracle test should be non-blocking | Adopted (F01.md §8.3 T-18) |

## 2. Review-lead pass 1 — verdict BLOCK

| # | Severity | Finding | Resolution |
|---|---|---|---|
| B1 | blocker | Verification claims without evidence: the post-change check_kit run, operator summary, state.md and docs-editor were listed as done before they happened | The evidence file and PR draft now mark pending items honestly. They were filled in only after the work actually ran. |
| B2 | blocker | Rollback contradiction: the app refused an "unknown" schema version, yet rollback runs N-1 against schema N | Minimum-compatible-schema rule added (foundation.md §6, F01.md §9, ADR D2). T-31 now starts the N-1 binary against schema N. |
| M1 | major | A 16 KiB body limit cannot hold a valid 10 000-character multibyte description | Limit raised to 64 KiB. Lengths counted in code points. T-16 gets a 4-byte case. |
| M2 | major | Refresh-token rotation race. A Keycloak outage could mass-revoke sessions. | Single-flight compare-and-set. `invalid_grant` revokes; transport errors get a bounded grace period. T-09b and T-09c, A-24, RISK-21. |
| M3 | major | Anonymous `/auth/login` wrote DB rows (write amplification) | Pre-auth state moved to an encrypted cookie. The consumed-state row is written only after the code exchange. A-22, T-41. |
| M4 | major | GitHub controls were listed as out of F01, while operations.md places them in F01 | Restated as F01 work done by a human. GATE now covers (a)–(d). |
| M5 | major | SC-05–SC-10, SC-16 and SC-22 were not gated, and §1 and §11 were misaligned | SC→test mapping added (F01.md §8.4). Sections aligned. |
| M6 | major | Catalogue check ran before the idempotency replay, so a retry could get a false 422 and burn sequence values. T-26 could be flaky. | Idempotency lookup moved first. Replay now survives deactivation. T-26 accepts 201 or 409. Request hash defined. |
| M7 | major | RISK-18 offered agent commit and push, which loosens a CLAUDE.md control | Option removed. Humans commit and push. *(The owner later explicitly authorised this commit; see §4.)* |
| M8 | major | RLS appeared both as blocking and as can-wait | Split into "deferral accepted" (blocking) and "enablement" (F02) |
| m1 | minor | §8.3 should be §8.4 | Fixed (now §8.5) |
| m2 | minor | §1.1 overclaimed test coverage | Reworded |
| m3 | minor | Audit grant disagreement (INSERT+SELECT vs insert-only) | INSERT only, no RETURNING |
| m4 | minor | Unflagged scope additions; "AEG-1" example vs prefix TBD | Additions table (foundation.md §3); example uses `<prefix TBD>` |
| m5 | minor | Status-code precedence undefined; T-20 listed an impossible 401 | Precedence table added; T-20 fixed |
| m6 | minor | Logout via fetch cannot follow the cross-origin 303; source of `id_token_hint` unclear | Logout is a form POST; the ID token is held encrypted |
| m7 | minor | No idle-expiry warning (WCAG 2.2.1) | SPA warning and an A11y-idle case |
| m8 | minor | Observability gaps: internal listener, `request_id`, log sanitisation | Specified (F01.md §5; A-23) |
| m9 | minor | Mid-request deactivation not detected under READ COMMITTED; `CONCURRENTLY` retry note | `FOR SHARE`; note removed |
| m10 | minor | Code-owner paths incomplete | **CO** markers in the file map |
| m11 | minor | Tools missing from the dependency list | "TBD in A02, stop and ask" list |
| m12 | minor | No MFA risk; RISK-12 blocker level undefined | RISK-20 added; levels defined |
| m13 | minor | No candidate diff fingerprint | Added to the evidence file |
| m14 | minor | Assumptions titled "resolved"; C12 narrowed the roadmap wording | Retitled "proposed outcome"; C12 restored |

## 3. Review-lead pass 2 — verdict READY FOR HUMAN REVIEW

Pass 2 confirmed that every pass-1 finding is fixed **in the files**. It raised ten minors, and the lead applied all of them as text fixes. Review-lead advised that no third pass is needed unless the fixes go beyond text.

| # | Finding | Resolution |
|---|---|---|
| 1 | The ID token was kept for logout but had no column and no PII coverage | `id_token_ciphertext` added; foundation.md §5 and RISK-14 extended |
| 2 | The §8.4 mapping pointed at assertions the test rows didn't make | Assertions added to T-03, T-04, T-05 and T-09 |
| 3 | The precedence table implied catalogue validation runs before replay; malformed `{id}` exception missing | Table split; exception noted |
| 4 | Logout form POST conflicted with the JSON-only rule | Exception documented; T-06 cases added |
| 5 | Stale "login attempts" wording | Fixed |
| 6 | Background SPA calls could keep idle sessions alive | Only user-initiated requests slide the idle window; T-08 case added |
| 7 | `/auth/*` rate limiting unspecified | Deferred to ingress (RISK-15); wording aligned |
| 8 | Authorisation SQL not marked as a code-owner path | `store/queries` marked CO |
| 9 | Added fields had no rationale | Rationale added (foundation.md §3) |
| 10 | T-34b missing from §11 | Added |

## 4. Process notes

- A Stop hook asked four times for a commit and push. The lead declined each time, citing FIRST-SESSION.md and CLAUDE.md, until **the owner explicitly instructed** a commit and push to `ccr-82fdc3d9-x4bdv3`. This record and the planning files were committed under that instruction.
- Security-lead and review-lead outputs mentioned `.claude/settings.json`, and the harness flagged those mentions. Both were treated as findings, not instructions. No `.claude` file was changed.
- No GitHub issue was read, created or updated. The A01 ↔ #1 mapping remains owner-supplied and unverified.

## 5. Product Owner independent architectural review of `514dcec` (2026-12-05)

This review was made by the human Product Owner, not by an agent. The decisions are recorded in the ADR-0001 Decision record and in docs/state.md.

| # | Owner finding | Disposition | Where |
|---|---|---|---|
| O1 | PostgreSQL has no `bytea(32)`. Use `bytea` with an explicit `octet_length` constraint. | Applied to `request_hash`, `id_hash` and `state_hash` | F01.md §4 |
| O2 | Sequence-gap assumption wrong: any rolled-back transaction that consumed a value may leave a gap | Applied. The incorrect claim "only this race path burns a sequence value" (introduced when fixing review-lead M6) was **removed and is recorded here**. Display numbers are documented as non-contiguous and not commit-ordered, and are never used for counting or ordering. | F01.md §7; ADR D3 |
| O3 | Define concurrent request behaviour during revalidation, refresh-token rotation failure and IdP outages | Applied: fresh / due / expired state machine, lease, backoff, hard cutoff, rotation-failure table, outage behaviour, revocation bound. Tests T-09c (revised), T-09d, T-09e. | F01.md §5.6; threat-model A-24, A-25 |
| O4 | Structured, rate-limited security telemetry for denied access attempts | Applied: event list, fields, exclusions, per-key token bucket with suppression summaries, complete counters, non-blocking sink, no timing oracle. SC-24, T-42, RISK-23. | F01.md §5.7; threat-model A-26, §9 |
| O5 | Explicitly separate application audit events from security events | Applied: separation contract and overlap rule. SC-25, T-43, RISK-25. | F01.md §5.8; foundation.md §5; threat-model §9 |
| O6 | Issue mapping: A01 = #1, A02 = #3, F01 = #33 (owner-verified) | Applied in every file. RISK-19 narrowed to the A03 and A04 numbers. | all |

Decision corrections the owner imposed, also applied:
- Grace is measured from the last successful identity validation, and failed refreshes never extend it.
- The maximum revocation target is 15 min.
- Emergency revocation is mandatory.
- Back-channel logout is evaluated before production (RISK-22).
- An end-to-end Google suspension test is required before pilot (RISK-01).
- RLS deferral is accepted for F01 only, with **ARCH-REQ-F02-RLS**.

**History preserved:** sections 1–4 above, and security-lead's original RLS dissent (threat-model.md §6, ADR D7), are unchanged apart from added owner-decision labels.

## 6. Security-lead review of the owner-correction delta (commit `0fbea81`), 2026-12-05

**Verdict: CHANGES REQUIRED.** Security-lead said A03 must not start until H-1 and H-2 are fixed in the text. The lead revised the text in the next commit, and security-lead re-reviewed it (§7).

| # | Severity | Finding | Disposition |
|---|---|---|---|
| H-1 | High | The grace period could exceed H: (i) a Due-path transport failure was served after a 3 s call that started at T−1 s; (ii) replica clock skew; (iii) the backoff shared the lease column, so an Expired request returned 401 without revoking; (iv) the Expired path did not require the success write to have committed | §5.6 rewritten. H_eff = `last_validated_at` + T − (refresh timeout + S), re-checked after every attempt. A skew guard against the PostgreSQL clock fails readiness. `last_validated_at` = time the request was sent. Separate `revalidation_not_before` column, ignored in the Expired state. Serving requires a 1-row conditional write. Lease expiry without validation revokes. Tests T-09c (ii, iii), T-09d (iii), T-44. |
| H-2 | High | Kill switch gaps: an in-flight refresh could restore tokens on a revoked row; re-login was possible while the IdP account stayed active; interface and actor undefined | Every token write requires `revoked_at IS NULL` and the lease, and revocation clears the lease and ciphertexts. The kill switch suspends the principal and the callback refuses disabled principals. It is an operator subcommand with no HTTP endpoint and an operator audit actor. **Principal suspension goes beyond the owner's "session revocation", so it is labelled proposed.** T-09 (b)–(d), A-27. |
| M-1 | Medium | The global cap could suppress authenticated and critical events. `client_net` could be spoofed. Summaries dropped `object_ref`. | Separate budgets; critical events never suppressed; per-key overflow summaries; up to 50 `object_refs` per summary; socket peer unless behind a configured trusted proxy, and release refuses to start without that setting. T-42 extended. |
| M-2 | Medium | The text claimed more approval than the owner gave: RISK-24 "accepted"; ID-token storage "approved"; stale "owner chooses" text in D6; R and T bounds unclear; RISK-02 both closed and blocking | RISK-24 and ID-token storage marked **pending owner**. D6 text updated. Startup bounds R ≤ 5, T ≤ 15, R < T (SC-26, T-44). RISK-02 kept open until verified in A03. |
| M-3 | Medium | Audit/security overlap untestable: the rule said "may" while T-43 required an event; actors undefined; idle-expiry audit unclear | "Must" for revocation, suspension and reinstatement. Actor and `request_id` rules defined. Idle and absolute expiry write no audit row. T-43 extended. |
| M-4 | Medium | Security stream missing from the canary and egress checks; `session_ref` could not be joined; personal-data classification wrong | Stream added to T-29 and the egress table. `session_ref` = HMAC(k, `id_hash`) with a rotation runbook. Truncated IP and principal ID classified as personal data. |
| Lows | Low | Error classification; ID-token `sub` binding; no `offline_access`; reuse-event tagging; enum CHECKs; `request_hash` NOT NULL; waiters must not hold DB connections; SC-10 wording; T-09(a) bound; `GENERATED ALWAYS` identity | All applied (F01.md §4, §5.6; threat-model SC-10) |

Security-lead confirmed as correct, with no change needed:
- the revocation bound while the IdP is reachable;
- kill-switch precedence;
- no new timing oracle;
- the sequence-gap and bytea corrections;
- **faithful preservation of the RLS dissent**.

## 7. Security-lead re-review of commit `a7c39f8`, 2026-12-05

**Verdict:** CHANGES REQUIRED, minor and text-only. Security-lead confirmed that H-1, H-2 and M-1 to M-4 are fixed in the text and that no High issue remains. It also confirmed that principal suspension is correctly labelled as proposed and that the RLS dissent is preserved. It asked for a diff check of R-1 before A03.

| # | Severity | Finding | Disposition |
|---|---|---|---|
| R-1 | Medium | The §5.1 callback could re-enable a suspended principal through the upsert, and did not refuse disabled principals | The callback refuses disabled principals. The upsert never writes `status`. T-09(c) asserts the status stays disabled, with no session and no `auth.login` row. |
| R-2 | Low | The §6 denial table lacked the suspended and revalidation-revoked 401 cases and the login-refused page | Rows added. The body never discloses suspension. |
| R-3 | Low | `subject_mismatch` was missing from the enum; `principal_disabled` was unused | Enum fixed |
| R-4 | Low | The lease bound ignored skew and write latency | L ≥ refresh timeout + 2S + write budget, so the default is 6 s. T-44 extended. |
| R-5 | Low | The operator audit lacked a person identity; the migrator role was too broad | `metadata.operator` is required. Dedicated least-privilege role `aegis_admin`. |
| R-6 | Low | ADR D6 mixed owner-approved and proposed mechanics | Split explicitly |
| R-7 | Low | `authn.login_refused_disabled` was not in the critical set | Added |

The diff check of these fixes is recorded in §8.

## 8. Security-lead diff check of R-1 to R-7 (commit `95533a1`), 2026-12-05

**Verdict: ACCEPTABLE.** All seven fixes are present, with no new High or Medium issue. Security-lead noted that a suspension landing between the callback check and session creation is still caught, because every request checks the principal status.

Non-blocking Lows, applied in the final planning commit:

1. Spell out the `aegis_admin` column grants, including the SELECT needed for its WHERE clauses, and extend T-40 to cover them. Applied (F01.md §5.6, T-40).
2. `aegis_admin` is a new role and credential, so it is a trust-boundary item and goes under the owner confirmation of the kill switch. Its credential stays out of the serving process. Applied (ADR "Not explicitly covered" list; PR checklist).

**Outstanding owner confirmations before A03:**
- the suspension-based kill switch with `aegis_admin`;
- RISK-24;
- ID-token storage (RISK-14);
- the proposed operational values.

RISK-01 remains a pilot blocker.


## 9. Product Owner second architectural review of `90bf961` (2026-12-05)

The owner accepted the six findings of §5 as addressed. The owner gave the planning package **conditional approval**, subject to three further findings. The owner also recorded the additional decisions listed in ADR-0001 "Decision record" and docs/state.md.

| Finding | Owner requirement (summarised) | Disposition |
|---|---|---|
| 1. Refresh lease race (F01.md §5.6) | The assumption "concurrent refresh winners are impossible" is too strong when leases expire. Define fencing for every refresh-related mutation: success, timeout, transport failure, `invalid_grant`, lease release and revocation. A stale holder must never overwrite a newer generation or clear another worker's lease. Add deterministic tests for an expired holder resuming after another replica's successful refresh. Preserve emergency-revocation precedence. | **Applied.** F01.md §4: `session_generation`, `revalidation_lease_epoch`, terminal-revocation trigger; `revalidation_lease_id` removed. §5.6.1: fencing predicate F(me), mutations M1–M7, invariants I1–I6, interleaving table, cancellation rule. The "Concurrent winners: impossible" row was replaced, and the earlier claim is acknowledged as too strong. Tests T-45 (the owner's required case, five outcomes plus release), T-46, T-47 (revocation precedence), T-48 (Expired-state waiters) and T-49 (interleaving enumeration). Threat A-28, RISK-26, foundation.md §6, ADR D6. Independent security-lead review: §10. |
| 2. GitHub protection bootstrap | Resolve the circularity between "required checks before A02" and "CI created in A02". Separate pre-A02 governance from controls that can only be activated and verified in A02. Document the administrator actions. Do not change settings. | **Applied.** New `docs/plan/github-governance.md`. RISK-05 split into RISK-05a (Phase 0, A02 precondition) and RISK-05b (activation and GATE, blocks A02 closure). GATE gains case (e), a missing required check. CODEOWNERS moves to Phase 0, since it may name paths that do not exist yet. One **read-only** API observation was recorded: `main` is unprotected and has no rulesets. **No setting was changed.** |
| 3. Claude workflow scope | Prepare a separate tooling proposal for `/sd-build F01 A02`, `/sd-review F01 A02` and `/sd-close F01 A02`, each restricted to the named issue. Do not modify `.claude` in this PR. | **Applied as a proposal only.** `docs/proposals/TOOL-001-issue-scoped-workflows.md`. `git diff 90bf961 -- .claude` is empty. RISK-27 records adoption or waiver as an A02-start precondition. |

**Additional decisions applied:**
- API status and error contract, catalogue and session endpoints, and the `description` and `status` fields are marked approved.
- D8 is marked approved.
- The kill-switch design and `aegis_admin` are marked approved, the latter in principle.
- RISK-24 is accepted. It is no longer a blocker, and it now also covers the stale-holder rotation case.
- ID-token storage is marked approved subject to F01.md §5.9 (new: AES-256-GCM with associated data, key ring and rotation, compromise removal, nulling on revocation, purge after passive expiry; SC-27, T-50, threat A-29).
- Every operational value is labelled provisional until integration testing.

**Lead's own corrections found while applying Finding 1:**
- The rotation-failure table said "affects 0 rows → 401 in every state". Under fencing, a 0-row write caused by a newer generation re-evaluates instead. The row was split.
- M1 and M2 now also require the session to be within idle and absolute expiry, so that a resumed holder cannot write ciphertexts that the §5.9 purge has just cleared.
- `aegis_admin` loses its grant on the removed `revalidation_lease_id` column and gets none on the fencing columns.
- The callback now reads the principal `FOR SHARE`, to order a login racing a suspension.
- The PR draft's stale "lease 5 s" was corrected to 6 s.

## 10. Security-lead independent review of Finding 1 (lease fencing), 2026-12-05

**Scope:** owner Finding 1 only (F01.md §4, §5.6, §5.6.1, §5.9 as it interacts with fencing, T-09–T-09e and T-45–T-50; threat-model A-24, A-25, A-27, A-28). Read-only, at the working tree of `0e12597`. The reviewer had no shell, so for the re-review the lead supplied the exact `git diff` output.

### 10.1 First review: verdict CHANGES REQUIRED (no High)

| ID | Severity | Finding | Fix applied by the lead |
|---|---|---|---|
| S-1 | Medium | A holder that stalls **after** the IdP answers, with no other claimer, could commit M2 and serve past `t_send` + T. In addition, the time at which `$now` is read was unspecified. | M2 predicate adds `$now < $t_send + T − (refresh timeout + S)`. On 0 rows, discard the tokens and revoke with M4 (`validation_window_expired`), because the stored token is already consumed. `$now` is read immediately before each statement. T-45(vii). |
| S-2 | Medium | The `token_unavailable` revocation was unfenced and missing from the mutation table. A stale holder whose key had been removed could revoke a newer generation committed under a new key. | New **M8**, fenced on the generation (not the epoch). §5.9 points to it. A null ciphertext from M1 is handled by M8. T-50(vi), T-49. |
| S-3 | Low | Unfenced `subject_mismatch` contradicted I2 | Recorded as a **deliberate exception** in I2 and A-28 (integrity breach → fail closed). T-47(d). |
| S-4 | Low | A fence stayed valid after release, so a duplicate handler could write twice. I6 assumed one send per claim. | F(me) adds `revalidation_lease_until IS NOT NULL` (single-use fence). No HTTP retries within a claim. M6 must be provably pre-send. T-45(vi), (viii). |
| S-5 | Low | The principal join's READ COMMITTED semantics and the lock order were underspecified | Locking rules: `revoked_at` is the authoritative fence; no `principal` row locks in M1–M6 and M8; the kill switch revokes with its own `UPDATE … WHERE principal_id`. T-47(c) adds a blocked M1. |
| S-6 | Low | The unfenced purge on a lagging replica could race M2 or the idle slide | Purge only rows expired by more than S. The idle slide requires both expiry times to be after `$now`. T-50(iii) adds a lagging-replica case. |
| S-7 | Low | Test fidelity issues: (i) T-45 could not happen against a faithful IdP; (ii) interleaving row 1 was not tested; (iii) T-49 used a seed rather than exhaustive enumeration; (iv) hook exclusion relied on one check; (v) "zero the buffers" cannot be guaranteed in Go. | (i), (ii) Faithful IdP mode (rotation and reuse) and a separate permissive mode for database-only proof; T-45(v) is now interleaving row 1. (iii) T-49 enumerates exhaustively to the bound. (iv) Three checks: symbol check, `go version -m` build settings, and a startup assertion. (v) Reworded to "never persisted, logged or emitted". |

Security-lead confirmed as sound:
- M1–M6 fencing after a newer claim;
- commits on an expired lease with an unchanged epoch (subject to S-1);
- M5 racing a new claim, and the 2L wait limit;
- M2 racing the kill switch;
- the callback `FOR SHARE`;
- the terminal-revocation trigger;
- the content of `session.refresh_fenced`.

### 10.2 Targeted re-review of the S-1 to S-7 fixes (commit `eb37205`): verdict CHANGES REQUIRED (Low only)

The lead supplied the exact `git diff 0e12597` output. Dispositions:

| ID | Disposition |
|---|---|
| S-1 | Resolved |
| S-2 | Partial (see S-8) |
| S-3 | Resolved as a documented exception. It departs from the owner's literal "never clear another worker's lease", so it **needs explicit owner acceptance**. An agent cannot decide it. |
| S-4 | Resolved |
| S-5 | Resolved |
| S-6 | Partial (see S-9) |
| S-7 | Resolved, with a remaining inconsistency (see S-10) |

New findings. Every remaining issue fails closed.

| ID | Severity | Finding | Fix applied by the lead |
|---|---|---|---|
| S-8 | Low (breaks the literal owner requirement) | M8 was fenced on the generation only. A stale claimer at (e, g) whose decrypt failed, for example during a key-ring rollout, could revoke the session and clear a newer claimer's live lease at (e+1, g). | M8 now uses the full F(me). Interleaving row and T-50(vii) added. |
| S-9 | Low | Two replicas can differ by 2S, not S. The S purge margin could cause a false `token_unavailable` revocation and a false critical event. | Margin set to 2S. The clock text is corrected. T-50(iii) runs the purger at +S and the lagging replica at −S. |
| S-10 | Low | M6's 0-row branch emitted no event, although T-45(vi) expected one. The cancellation paragraph omitted M7 and M8. An expiry was mislabelled as "stale". | M6 now emits the event. The paragraph now includes M7 and M8. `refresh_fenced` carries `reason` = `stale_fence`, `released` or `session_expired`. |

Confirmed as sound:
- the M2 time term with its M4 fallback;
- single-use fences combined with the unclaimed late commit;
- the idle-slide condition;
- the kill-switch paths.

### 10.3 Final check of the S-8 to S-10 fixes (commit `48bee7f`)

The check covered only the S-8 to S-10 fixes, using the exact `git diff eb37205` output. Verdict: **CHANGES REQUIRED, for two text corrections only. The design is acceptable.**

| ID | Disposition | Correction applied by the lead in the final commit |
|---|---|---|
| S-8 | Partial: the §5.9 "Decrypt failure" row still described M8 as fenced on the generation | Row now says M8 uses the full F(me), and 0 rows → re-evaluate |
| S-9 | Resolved. The 2S purge margin was verified at the boundary, so M1 can no longer return a null ciphertext from a purged row. | — |
| S-10 | Resolved, with a wording gap: M6 hard-coded `stale_fence` | M6 now classifies the reason like every other fenced write |
| S-11 (new, Low, documentation) | "Every cross-replica margin uses 2S" was false for H_eff. H_eff is safe only while refresh timeout ≥ S, and nothing enforced that. | §5.6 wording corrected. Startup now refuses refresh timeout < S. T-44 and SC-26 extended. |
| Minor | The T-50(v) canary scan did not list case (vii) | Added |

**These last corrections were applied exactly as the reviewer specified, and were not sent back for another review.** This is recorded as a skipped re-check. The corrections only change text and add a startup refusal.

**Security-lead's conclusion on owner Finding 1:** once these corrections are made, the fencing design is acceptable. One item remains for the owner: **explicit acceptance of the deliberate exception that a stale holder's `subject_mismatch` revokes unfenced** (I2, A-28, ADR-0001). That exception can clear another worker's live lease, which departs from the literal wording of Finding 1. It fails closed.

## 11. Remaining blockers after the second owner review

| Blocker | Owner | Blocks |
|---|---|---|
| ~~Owner re-review of Findings 1–3, including the `subject_mismatch` exception and F01.md §5.9~~ **Resolved** by the owner's re-review of `9fb8430` (§12): the exception was rejected (Final Decision 1) and §5.9 was accepted (Final Decision 2). Remaining: the owner's final confirmation. | Product Owner | A01 acceptance |
| Human merge of PR #41, then the owner's "A01 accepted" entry | Product Owner | A02 start |
| Phase 0 of github-governance.md, including the reviewer and code-owner identities (P0-7) | Repository administrator, Product Owner | A02 start (RISK-05a) |
| TOOL-001 adopted (separate PR) or waived | Product Owner | A02 start (RISK-27) |
| Credential-free, egress-restricted runner attestation | Platform owner, security owner | A02 (RISK-06) |
| Named humans for the risk-owner roles | Product Owner | F01 acceptance |
| Phase 1 and Phase 2 (required checks and GATE (a)–(e)) | Repository administrator | A02 closure (RISK-05b) |
| A03 and A04 issue numbers; exact `aegis_admin` grants; RISK-11 | Product Owner | A03, A04 |
| Not run: executable tests, secret scan, SAST, dependency scan (no code exists) | — | Covered from A02 onward |
| No independent agent review of Findings 2 and 3 (governance plan, TOOL-001) | — | Covered by the owner's re-review |

## 12. Owner re-review of `9fb8430`, final decisions and focused review (2026-12-05)

**Owner outcome:**
- The foundation architecture is accepted in principle.
- Finding 2 (governance) is accepted.
- TOOL-001 is accepted as a proposal, to be implemented in a separate tooling PR after A01.
- The owner independently verified the S-10 and S-11 fixes.
- **Final Decision 1:** the unfenced `subject_mismatch` exception (S-3) is rejected.
- **Final Decision 2:** §5.9 is accepted, with the retention wording to be corrected.
- Issue mapping: A03 = #2, A04 = #4.

The owner directed one focused review of the changed semantics, with no further full review cycle unless a High or Critical issue is found.

**Focused security-lead review** of `git diff 9fb8430` (F01.md, threat-model.md), read-only. Verdict: **CHANGES REQUIRED, with small text edits only. No High or Critical finding.** The reviewer confirmed that both decisions are implemented at their core: M4 fenced, M7 limited to logout and the kill switch, I2 without exception, A-28 updated, `session.subject_mismatch` critical, the cleanup wording now a target with a 2S margin, and the key-copy checklist present.

| # | Severity | Finding | Applied |
|---|---|---|---|
| 1 | Medium | The §5.6 Expired row's "M4 0 rows → re-evaluate" could let a stale `subject_mismatch` holder serve from g+1 | Exception added: 401 without re-evaluating. T-49 oracle extended. T-47(d) covers the Expired state too. |
| 2 | Medium | The overdue gauge was recomputed only by the purge, so a failed purge left a stale 0, and T-50(viii) was inconsistent | Gauge computed separately, with its own last-computed timestamp. Alerts added for "gauge not computed" and "metrics absent". T-50(viii) split into connection-loss and UPDATE-timeout variants. |
| 3 | Low | The startup pass could hold readiness indefinitely | Time and batch budget (provisional), then the pass continues in the background. T-50(ix) aligned. |
| 4 | Low | Cost of the overdue query | Capped count plus a partial index on the expiry columns where a ciphertext is present |
| 5 | Low | The key-rotation wait was tied to an alert threshold | Stated on its own: 12 h + purge interval + 2S + overdue grace |
| 6 | Low | Mismatching tokens and the other subject's `sub` were not covered; "B detects it" was wrong after a commit | Tokens are discarded, never logged, and the raw `sub` is never in the event. Detection happens at the next refresh of g+1, within R. |
| 7 | Low | Leftover wording in the PR draft and in this file's §11 | Corrected. The §11 item is marked resolved. |

As the owner directed, these fixes were applied **without another review round**, because none is High or Critical. This is recorded as a skipped re-check.
