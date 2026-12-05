# Change summary

**DRAFT — not opened. A human reviews, commits, pushes and opens the PR.**

| Field | Value |
|---|---|
| Change | Foundation architecture, threat model, F01 contract and risk register for owner approval |
| Backlog item | F01 / **A01** "Approve architecture and threat model" |
| GitHub issue | #1 (owner-supplied mapping; confirm before linking) |
| Requirements | R01, R02, R03 |
| Base | `85f8858a57ac0643c086e87b566417c3396fd814` |
| Candidate | The commit that a human creates from this working tree (not yet created) |

**User outcome:** none directly. This PR records the decisions that must be approved before any F01 code is written (docs/backlog.md A01: "Obtain owner decision before coding").

## Scope

| Item | Detail |
|---|---|
| Files | `docs/plan/{foundation,F01,threat-model,risks,operator-summary,A01-pr-draft}.md`, `docs/decisions/ADR-0001-foundation-stack.md`, `docs/evidence/F01-A01.md`, `docs/state.md` (appended) |
| New dependencies | None. ADR-0001 *proposes* a dependency set; each one gets its review in A02. |
| Explicit exclusions | No application code, SQL, CI, manifests or `.claude` changes. No GitHub configuration. No external contact. |

## Verification

- `scripts/check_kit.py` results before and after the change, with timestamps, are recorded in docs/evidence/F01-A01.md. Only runs that actually happened are listed there.
- Specialist analysis, all read-only:

  | Agent | Mode |
  |---|---|
  | architecture-lead | read-only |
  | security-lead | read-only, independent |
  | test-engineer | plan-only, no writes |
  | review-lead | review of the drafts; findings and re-review in the evidence file |

- No executable tests apply to A01.

### Independent human review checklist

- [ ] C1–C15 in foundation.md §1 match docs/product.md, roadmap.md, security.md and operations.md.
- [ ] §1.1: submit-for-any-customer (C2) is a separate action from reading another's ticket (C3). No shared predicate.
- [ ] Assumption outcomes X1–X11 are acceptable, especially X4 (a project without a support-group mapping is not an intake rejection) and X10 (team = department).
- [ ] ADR-0001 D1–D8: approve, amend or reject each one. The record is in docs/state.md "Owner approvals".
- [ ] Residual risk accepted or rejected: display-number volume inference (RISK-11).
- [ ] RLS **deferral accepted** with SC-20 as the compensating control, or rejected in favour of security-lead's dissent (D7, RISK-12). Enablement itself is decided in F02.
- [ ] Encrypted refresh-token storage (D6, RISK-14) is an acceptable trust-boundary change.
- [ ] F01.md §6 denial table and §8 acceptance cases are complete for R01–R03.
- [ ] Rollback (F01.md §9) works using only additive migrations.
- [ ] Risk owner roles are assigned to named humans (risks.md).
- [ ] No secrets, real data, private infrastructure or personal data appear in these files.
- [ ] GitHub protection (RISK-05) is scheduled with the repository administrator.

## Deployment

Not applicable: documentation only. There is no configuration, migration, metric or rollout. **Rollback:** revert the commit.

## Remaining work

### Blocking open questions (owner): three decisions, with recommended answers

1. **Stack and toolchain. Blocks A02.**
   - Approve ADR-0001 D1 (Go + same-origin BFF in one binary + Vite React TS + PostgreSQL), D2 (pgx, sqlc, goose; migrator and app roles) and D4 (pinned Keycloak container with local TLS).
   - *Recommended: approve.* Keep server-rendered Go templates as the fallback if A02 rejects the npm set.
2. **F01 data and API contract. Blocks A04.**
   - D3: UUID paths plus a display number. Accept RISK-11, the volume inference.
   - X2: `reporter_principal_id` in place of "owner".
   - X10: team = department, which fixes the field names.
   - X4: an unmapped project is not rejected at intake.
   - The added endpoints and fields: catalogue, session, description, status, reference, and a required Idempotency-Key.
   - The status codes and precedence in F01.md §5–§6.
   - D7: **accept RLS deferral** with SC-20.
   - *Recommended: approve all as proposed.*
3. **Session and revocation. Blocks A03.**
   - D5: opaque `__Host-` SameSite=Strict session, 30 min idle / 12 h absolute, encrypted pre-auth cookie.
   - D6: 5-minute single-flight refresh revalidation and a kill switch. Encrypted refresh-token storage is a trust-boundary change (RISK-14). Bounded grace on Keycloak outage, never exceeding the target (RISK-21).
   - Name the identity owner for RISK-01.
   - *Recommended: approve, with the 15-minute target as a configurable placeholder.*

### Human preconditions for A02 (actions, not decisions)

- RISK-05: GitHub protection and CODEOWNERS.
- RISK-06: agent and CI isolation attestation.
- RISK-19: confirm the issue numbers.

### Can wait

- Revocation target value (before pilot).
- **RLS enablement** (F02 ADR).
- Outbox and River (F05).
- Reports query builder (F06).
- Display prefix and Redmine namespace (F07).
- Back-channel logout and MFA policy (before pilot).

### Next issue

A02 becomes eligible **only after** A01 is accepted by the owner, and its GitHub issue number must be supplied, not inferred.

### Required human reviewers

| Role | Covers |
|---|---|
| Product/engineering owner | ADR |
| Security owner | Threat model, D5–D7 |
| Identity administrator | RISK-01, RISK-13 |
| Repository administrator | RISK-05 |
