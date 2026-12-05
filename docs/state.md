# Delivery ledger
Current phase: F01/A01 owner decisions recorded (2026-12-05), corrections applied, planning PR awaiting independent human review — A01 not yet accepted
Accepted slices: none
Owner approvals: 2026-12-05 Product Owner — ADR-0001 D1–D7 approved with corrections (D7 RLS deferral for F01 only; ARCH-REQ-F02-RLS). D8 not addressed. See the entry of that date.
Current baseline: docs/product.md v1
Approved stack (ADR-0001, 2026-12-05): Go + same-origin BFF, embedded React/Vite/TypeScript, PostgreSQL, pgx, sqlc, goose, containerised Keycloak with local TLS
Next: human review and merge of the planning PR, then the owner records A01 accepted; complete the A02 (#3) preconditions; then /sd-build F01 scoped to A02 in a fresh session

Append dated entries with branch, base, scope, agent names, decisions, checks run, outstanding failures, evidence paths and exact next command. Owner approvals must refer to actual human decisions. Never infer approval from elapsed time or prior discussion.

## 2026-12-05: F01/A01 foundation planning session

### Session facts

| Field | Value |
|---|---|
| Branch | `ccr-82fdc3d9-x4bdv3` (mandated by the session environment; README suggests `plan/foundation`) |
| Base | `85f8858a57ac0643c086e87b566417c3396fd814`, clean tree |
| Scope | A01 "Approve architecture and threat model" (R01, R02, R03). GitHub #1 is the owner-supplied mapping and was **not verified remotely**. |
| Mode | Planning only. No application code, installs or external contact. Committed and pushed to `ccr-82fdc3d9-x4bdv3` **on the owner's explicit instruction** after planning completed. That instruction authorised the push only; it is not an approval of any decision. |

### Agents used (actual)

| Agent | What it did |
|---|---|
| architecture-lead | Read-only |
| security-lead | Read-only and independent, given the same baseline |
| test-engineer | Plan-only: no writes, no execution |
| review-lead | Pass 1: BLOCK (2 blockers, 8 majors). Pass 2: READY FOR HUMAN REVIEW (10 minors, applied by the lead) |
| docs-editor | Wrote the operator-summary draft |

- No agent was unavailable.
- Writer agents (api-engineer, web-engineer, platform-engineer) were deliberately not used.

### Proposed decisions (not approved)

- ADR-0001 D1–D8.
- Three blocking decisions, listed with recommended answers in `docs/plan/A01-pr-draft.md`:
  1. stack and toolchain (blocks A02);
  2. F01 data and API contract (blocks A04);
  3. session and revocation (blocks A03).
- The security-lead dissent on deferring RLS is recorded in `docs/plan/threat-model.md` §6.

### Checks

| Check | Result |
|---|---|
| `scripts/check_kit.py` pre-change | PASS |
| `scripts/check_kit.py` post-change | See `docs/evidence/F01-A01.md` |
| Tests, scans | NOT RUN (none exist yet; effect recorded in the evidence file) |
| Outstanding failures | none |

### Evidence and paths

- `docs/plan/foundation.md`
- `docs/plan/F01.md`
- `docs/plan/threat-model.md`
- `docs/plan/risks.md`
- `docs/plan/operator-summary.md`
- `docs/plan/A01-pr-draft.md`
- `docs/decisions/ADR-0001-foundation-stack.md`
- `docs/evidence/F01-A01.md`
- `docs/evidence/F01-A01-review-findings.md`

### Remaining questions (owner)

- The three blocking decisions.
- Named humans for every risk owner role.
- RISK-11 volume residual.
- RISK-14 and RISK-21.
- Confirm the A01 ↔ #1 mapping and supply issue numbers for A02–A04.
- Human preconditions RISK-05 (GitHub protection) and RISK-06 (agent and CI isolation).

### Next eligible issue

A02, **only after** A01 is accepted by the owner. Its issue number has not been supplied.

### Exact next command after approval

`/sd-build F01`, scoped to A02, on a new feature branch, in a fresh Opus session.

### Owner approvals for this entry

none (to be recorded by a human)

## 2026-12-05: Product Owner decisions on F01/A01 (recorded by the lead)

The decisions below are **human decisions** stated by the session's human owner, acting as Product Owner, after an independent architectural review of commit `514dcec`. The lead only recorded them.

| Field | Value |
|---|---|
| Issues (owner-verified) | F01 tracking #33, A01 #1, A02 #3 |
| Branch | `ccr-82fdc3d9-x4bdv3` |
| Base | `85f8858` |
| Reviewed plan | `514dcec` |

### Approved

| Item | Decision |
|---|---|
| ADR-0001 D1, D2, D4 | Approved |
| Contract | UUID identifiers, human-readable references, `reporter_principal_id`, department-based routing, idempotency keys, unmapped projects accepted into a visible queue |
| D7 | RLS deferral for **F01 only**. ARCH-REQ-F02-RLS: architecture review of RLS before the F02 multi-team permission model is finalised. |
| D5 / D6 | Opaque server-side session; idle 30 min; absolute 12 h; revalidation 5 min; maximum revocation 15 min; encrypted server-side refresh tokens; mandatory emergency revocation. Grace is measured from the last successful identity validation, and failed refreshes never extend it. Back-channel logout evaluated before production. Google suspension propagation through Keycloak tested end to end before pilot. |

**Not addressed** (remain proposed):
- D8;
- the kill switch as principal suspension;
- RISK-24;
- proposed operational values;
- the catalogue and session endpoints;
- the `description` and `status` fields;
- the status-code table;
- RISK-11 residual;
- ID-token storage for the logout hint;
- named risk owners.

### Owner findings and corrections

Findings 1–6 were applied: bytea `octet_length`, sequence gaps, concurrent revalidation behaviour, rate-limited security telemetry, audit vs security separation, and the issue mapping. See `docs/evidence/F01-A01-review-findings.md` §5–§6.

### Agents used in this update

security-lead, read-only review of the security design delta. Verdict CHANGES REQUIRED (H-1, H-2, M-1 to M-4); the lead fixed the text; security-lead re-reviewed it. Results in review findings §6 and §7.

### Checks

`scripts/check_kit.py`. Results and timestamps are in `docs/evidence/F01-A01.md`.

### Commit, push and PR

Authorised by the owner. The PR is from `ccr-82fdc3d9-x4bdv3` into `main`. **Not merged. No issue closed. No implementation started.**

### Acceptance

A01 is **not accepted**. The owner records acceptance after human review and merge.

### Next eligible issue

A02 (#3), after A01 is accepted and the preconditions in `docs/plan/A01-pr-draft.md` are met.

### Exact next command

`/sd-build F01`, scoped to A02, in a fresh Opus session, on a new branch for issue #3.

