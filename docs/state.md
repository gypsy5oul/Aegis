# Delivery ledger
Current phase: foundation plan drafted (F01/A01), awaiting owner review — nothing approved
Accepted slices: none
Owner approvals: none
Current baseline: docs/product.md v1
Proposed stack: Go, React TypeScript and PostgreSQL
Next: owner reviews docs/plan/A01-pr-draft.md and records decisions below; then /sd-build F01 (A02 only)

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
