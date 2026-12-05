# Change summary

F01 foundation planning package for **A01 — Approve architecture and threat model**.

| Field | Value |
|---|---|
| GitHub issues | Refs #1 (A01), tracking #33 (F01). Also mapped: A02 #3, A03 #2, A04 #4. These are references only; nothing in this PR closes an issue. |
| Requirements | R01, R02, R03 |
| Base | `85f8858` (main) |
| Branch | `ccr-82fdc3d9-x4bdv3` |
| Owner status | Foundation architecture **accepted in principle** after the owner's re-review of `9fb8430` (2026-12-05). Final Decisions 1–2 and the issue mapping are applied. **A01 is not accepted** until the owner's final confirmation. |

**User outcome:** none directly. The PR records the architecture, threat model, F01 contract, risk register and the **Product Owner decisions of 2026-12-05**, which are needed before any F01 code is written (docs/backlog.md A01: "Obtain owner decision before coding").

**Owner decisions recorded** (ADR-0001 "Decision record", docs/state.md):

| Item | Decision |
|---|---|
| D1, D2, D4 (stack) | Approved: Go, same-origin BFF, embedded React/Vite/TS, PostgreSQL, pgx, sqlc, goose, containerised Keycloak with local TLS |
| D3 and contract | Approved: UUIDs, human-readable references, `reporter_principal_id`, department-based routing, idempotency keys, unmapped projects accepted into a visible queue |
| D7 | RLS deferral accepted **for F01 only**. **ARCH-REQ-F02-RLS** created. Security-lead dissent preserved. |
| D5, D6 (sessions) | Approved: idle 30 min, absolute 12 h, revalidation 5 min, revocation target ≤ 15 min, encrypted refresh-token storage, mandatory emergency revocation. Grace is measured from the last successful validation and never extended by failures. Back-channel logout evaluated before production. Google suspension propagation tested end to end before pilot. |
| D8 | Approved (second review): outbox deferred, no jobs in F01 |
| F01 API | Approved (second review): status and error contract with precedence, `GET /api/v1/catalogue`, `GET /api/v1/session`, `description` and `status` fields |
| Emergency revocation | Approved (second review): principal suspension, re-login blocked until explicit reinstatement; least-privilege `aegis_admin` role **in principle** |
| RISK-24 | **Accepted** by the owner: re-authentication after a lost rotated refresh-token response |
| ID-token storage | Approved **subject to** documented encryption-key management and retention, now F01.md §5.9 |
| Operational values | **Provisional until integration testing** |
| Governance plan; TOOL-001 | Accepted (third review); TOOL-001 as a proposal, implemented in a separate tooling PR after A01 |
| Final Decision 1 | Unfenced `subject_mismatch` exception **rejected**: every refresh-derived mutation is fenced; a stale holder returns 401 and emits a critical event; only logout and emergency suspension revoke unconditionally |
| Final Decision 2 | §5.9 accepted; the purge is an operational target with a 2S margin, startup reconciliation, failure handling, overdue monitoring and alerting; erasure is claimed only once every retained key copy is destroyed |

**Owner findings 1–6** (first review): applied and accepted as addressed. See `docs/evidence/F01-A01-review-findings.md` §5.

**Owner findings of the second review** (see review findings §9–§10):

| Finding | Applied in |
|---|---|
| 1. Refresh lease race | F01.md §4 and new §5.6.1: fencing token (`revalidation_lease_epoch`, `session_generation`) on every refresh-related write (M1–M6), unfenced revocation for explicit logout and the kill switch only (M7); `subject_mismatch` is fenced (owner Final Decision 1), terminal-revocation trigger, invariants I1–I6. Deterministic tests T-45–T-49. Threat A-28, RISK-26. Independent security-lead review: findings §10. |
| 2. GitHub protection bootstrap | New `docs/plan/github-governance.md`: Phase 0 (administrator, before A02), Phase 1 (activation of required checks during A02), Phase 2 (GATE (a)–(e)). RISK-05 split into 05a/05b. **No GitHub setting was changed by an agent.** |
| 3. Workflow scope | New proposal `docs/proposals/TOOL-001-issue-scoped-workflows.md` (`/sd-build F01 A02`, `/sd-review F01 A02`, `/sd-close F01 A02`). **`.claude` is unchanged in this PR.** RISK-27. |

## Scope

**Files:**

| Location | Files |
|---|---|
| `docs/plan/` | `foundation.md`, `F01.md`, `threat-model.md`, `risks.md`, `operator-summary.md`, `A01-pr-draft.md`, `github-governance.md` |
| `docs/proposals/` | `TOOL-001-issue-scoped-workflows.md` |
| `docs/decisions/` | `ADR-0001-foundation-stack.md` |
| `docs/evidence/` | `F01-A01.md`, `F01-A01-review-findings.md` |
| `docs/` | `state.md` |

**New dependencies:** none. ADR-0001 lists the set proposed for review in A02. §5.9 uses only the Go standard library.

**Explicit exclusions:**
- No application code, SQL, CI, manifests or `.claude` changes.
- No GitHub configuration. One read-only settings query was made (github-governance.md §1). No issue closed or updated.
- **Implementation has not started.**

## Verification

| Check | Result |
|---|---|
| `scripts/check_kit.py` | PASS before and after every change set. Timestamps and output are in `docs/evidence/F01-A01.md`. |
| Scope | Only `docs/` differs from `85f8858` |
| Executable tests | None apply to A01, which is planning |
| Secret, SAST and dependency scans | Not run. The tooling arrives in A02. |

Independent reviews by agents (agent reviews, **not approvals**):

| Agent | Work |
|---|---|
| architecture-lead | Proposal |
| security-lead | Threat model. Owner-correction delta: CHANGES REQUIRED → fixed → re-review → diff check **ACCEPTABLE**. Finding 1 fencing design: see review findings §10. |
| test-engineer | Plan-only test matrix |
| review-lead | Pass 1: BLOCK. Pass 2: READY FOR HUMAN REVIEW. Did not re-review the later deltas. |

The full findings record, with dispositions, is in `docs/evidence/F01-A01-review-findings.md`.

### Independent human review checklist

- [ ] Owner decisions are reproduced faithfully in ADR-0001, docs/state.md and risks.md. Nothing claims more approval than was given.
- [ ] Finding 1 and Final Decision 1: every refresh-derived write in F01.md §5.6.1 is fenced, `subject_mismatch` included, and only logout and emergency suspension are unfenced; a stale holder cannot overwrite a newer generation or clear another worker's lease; emergency revocation keeps precedence; T-45 covers an expired holder resuming after another replica's successful refresh.
- [ ] Finding 2: the Phase 0 / Phase 1 / Phase 2 split in github-governance.md removes the circularity, and the administrator actions are complete.
- [ ] Finding 3: TOOL-001 matches the intent. Decide to approve, amend or reject it in a separate PR.
- [ ] F01.md §5.9 meets the condition attached to the ID-token approval (key management and retention).
- [ ] Items still not explicitly covered (ADR-0001 Decision record) are confirmed or amended: RISK-11 residual, the fencing design, §5.9, the governance plan, TOOL-001, the exact `aegis_admin` grants, and named owners.
- [ ] Security-lead's original RLS dissent is preserved (threat-model.md §6, ADR D7).
- [ ] No secrets, real data, private infrastructure or personal data appear in the files.

## Deployment

Documentation only: no configuration, migration, metric or rollout. **Rollback:** revert the merge commit.

## Remaining work

**Preconditions before A02 (#3) implementation:**
1. The owner gives final confirmation. A human merges this PR, and the owner records **A01 accepted** in docs/state.md. Agents do not mark acceptance.
2. **RISK-05a:** the repository administrator completes **Phase 0** of `docs/plan/github-governance.md` and records it. This includes the owner's decision on the reviewer and code-owner roles (P0-7).
3. **RISK-27:** the TOOL-001 tooling PR (separate, after A01) is merged, or the owner explicitly waives it for A02.
4. **RISK-06:** attestation that agent and CI runners are credential-free with restricted egress.
5. Assign named owners to the risk roles.

**During and after A02:** Phase 1 (required checks activated right after the A02 workflow merges) and Phase 2 (GATE (a)–(e)) are recorded before A02 closes (RISK-05b).

**Later:**

| Item | When |
|---|---|
| Confirmation of F01.md §5.9 and the exact `aegis_admin` grants | Before A03 merges |
| T-45–T-50 passing; provisional values confirmed by integration testing | A03 |
| RISK-11 accept or reject | Before the A04 contract freeze |
| ARCH-REQ-F02-RLS | Before the F02 permission model |
| RISK-01 end-to-end suspension test | Before pilot |
| RISK-22 back-channel logout evaluation | Before production |

**Required human reviewers:**

| Role | Covers |
|---|---|
| Product Owner | Decisions, Findings 1–3, TOOL-001 |
| Security owner | Threat model, F01.md §5.6–§5.9 |
| Identity administrator | RISK-01, RISK-13, RISK-20, RISK-22 |
| Repository administrator | RISK-05a/05b, github-governance.md |

**Do not merge without independent human review.**
