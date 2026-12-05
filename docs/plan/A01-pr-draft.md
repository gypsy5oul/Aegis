# Change summary

F01 foundation planning package for **A01 — Approve architecture and threat model**.

| Field | Value |
|---|---|
| GitHub issues | Refs #1 (A01), tracking #33 (F01). These are references only; nothing in this PR closes an issue. |
| Requirements | R01, R02, R03 |
| Base | `85f8858` (main) |
| Branch | `ccr-82fdc3d9-x4bdv3` |

**User outcome:** none directly. The PR records the architecture, threat model, F01 contract, risk register and the **Product Owner decisions of 2026-12-05**, which are needed before any F01 code is written (docs/backlog.md A01: "Obtain owner decision before coding").

**Owner decisions recorded** (ADR-0001 "Decision record", docs/state.md):

| Item | Decision |
|---|---|
| D1, D2, D4 (stack) | Approved: Go, same-origin BFF, embedded React/Vite/TS, PostgreSQL, pgx, sqlc, goose, containerised Keycloak with local TLS |
| D3 and contract | Approved: UUIDs, human-readable references, `reporter_principal_id`, department-based routing, idempotency keys, unmapped projects accepted into a visible queue |
| D7 | RLS deferral accepted **for F01 only**. **ARCH-REQ-F02-RLS** created. Security-lead dissent preserved. |
| D5, D6 (sessions) | Approved: idle 30 min, absolute 12 h, revalidation 5 min, revocation target ≤ 15 min, encrypted refresh-token storage, mandatory emergency revocation. Grace is measured from the last successful validation and never extended by failures. Back-channel logout evaluated before production. Google suspension propagation tested end to end before pilot. |

**Owner findings 1–6:** applied. See `docs/evidence/F01-A01-review-findings.md` §5.

## Scope

**Files:**

| Location | Files |
|---|---|
| `docs/plan/` | `foundation.md`, `F01.md`, `threat-model.md`, `risks.md`, `operator-summary.md`, `A01-pr-draft.md` |
| `docs/decisions/` | `ADR-0001-foundation-stack.md` |
| `docs/evidence/` | `F01-A01.md`, `F01-A01-review-findings.md` |
| `docs/` | `state.md` |

**New dependencies:** none. ADR-0001 lists the set proposed for review in A02.

**Explicit exclusions:**
- No application code, SQL, CI, manifests or `.claude` changes.
- No GitHub configuration. No issue closed or updated.
- **Implementation has not started.**

## Verification

| Check | Result |
|---|---|
| `scripts/check_kit.py` | PASS before and after every change set. Timestamps and output are in `docs/evidence/F01-A01.md`. |
| Executable tests | None apply to A01, which is planning |
| Secret, SAST and dependency scans | Not run. The tooling arrives in A02. |

Independent reviews by agents (agent reviews, **not approvals**):

| Agent | Work |
|---|---|
| architecture-lead | Proposal |
| security-lead | Threat model. Owner-correction delta: CHANGES REQUIRED → fixed → re-review CHANGES REQUIRED (minor) → fixed → diff check **ACCEPTABLE**. |
| test-engineer | Plan-only test matrix |
| review-lead | Pass 1: BLOCK. Pass 2: READY FOR HUMAN REVIEW. |

The full findings record, with dispositions, is in `docs/evidence/F01-A01-review-findings.md`.

### Independent human review checklist

- [ ] Owner decisions are reproduced faithfully in ADR-0001, docs/state.md and risks.md. Nothing claims more approval than was given.
- [ ] Owner findings 1–6 are correctly applied:

  | Finding | Where |
  |---|---|
  | bytea `octet_length` | F01.md §4 |
  | Sequence gaps | F01.md §7, ADR D3 |
  | Revalidation concurrency | F01.md §5.6 |
  | Telemetry | F01.md §5.7, SC-24 |
  | Audit vs security events | F01.md §5.8, SC-25 |
  | Issue mapping | everywhere |

- [ ] The §5.6 state machine satisfies "failed refreshes never extend grace".
- [ ] Security-lead's original RLS dissent is preserved (threat-model.md §6, ADR D7).
- [ ] Items not explicitly covered by the owner decision are confirmed or amended:
  - `GET /api/v1/catalogue` and `GET /api/v1/session`;
  - the `description` and `status` fields;
  - the status-code table and its precedence (F01.md §5–§6);
  - RISK-11 volume-inference residual;
  - encrypted ID-token storage for the logout hint (RISK-14);
  - ADR D8 (no outbox in F01);
  - the kill switch implemented as **principal suspension plus refused re-login** through an operator subcommand using a new least-privilege `aegis_admin` DB role and credential. This goes beyond "session revocation" and is a trust-boundary item (security-lead H-2; F01.md §5.6);
  - RISK-24: fail-closed re-login after a lost rotation response;
  - proposed operational values: refresh timeout 3 s, clock skew 1 s, lease 5 s, backoff 30 s, telemetry budgets.
- [ ] Named humans are assigned to the risk-owner roles in risks.md.
- [ ] No secrets, real data, private infrastructure or personal data appear in the files.

## Deployment

Documentation only: no configuration, migration, metric or rollout. **Rollback:** revert the merge commit.

## Remaining work

**Preconditions before A02 (#3) implementation:**
1. A human reviews and merges this PR, and the owner records **A01 accepted** in docs/state.md. Agents do not mark acceptance.
2. RISK-05: the repository administrator configures branch and tag protection, required checks, and CODEOWNERS for the CO paths. Proven by GATE (a)–(d) during A02.
3. RISK-06: attestation that agent and CI runners are credential-free with restricted egress.
4. Confirm or amend the items not explicitly covered above, especially those that affect A02:
   - the status-code and error contract, which goes into `contracts/openapi.yaml`;
   - D8.
5. Assign named owners to the risk roles.

**Later:**

| Item | When |
|---|---|
| A03 and A04 GitHub issue numbers | Before those branches |
| ARCH-REQ-F02-RLS | Before the F02 permission model |
| RISK-01 end-to-end suspension test | Before pilot |
| RISK-22 back-channel logout evaluation | Before production |

**Required human reviewers:**

| Role | Covers |
|---|---|
| Product Owner | Decisions |
| Security owner | Threat model, §5.6–§5.8 |
| Identity administrator | RISK-01, RISK-13, RISK-20, RISK-22 |
| Repository administrator | RISK-05 |

**Do not merge without independent human review.**
