# F01 / A01 operator summary (PROPOSED)

*Drafted by docs-editor from the planning files. The lead checked it against the sources and updated it for the final review outcome.*

## What this is

This is a proposed planning package for backlog F01/A01 "Approve architecture and threat model".

| Item | State |
|---|---|
| GitHub issue | #1. The owner supplied this mapping; it has not been verified remotely. |
| Approval | **Nothing is approved** |
| Implementation | **Nothing is implemented, and no code exists** |
| Base | `85f8858` |
| Files | Uncommitted |

## Task steps by role

| Role | Steps | Expected result |
|---|---|---|
| Product/engineering owner | 1. Confirm the A01 ↔ #1 mapping (RISK-19). 2. Name the ADR-0001 owner. 3. Decide the three blocking items below. 4. Assign named humans to every owner role in `docs/plan/risks.md`. 5. Decide the revocation target (RISK-02) and the display-number volume residual (RISK-11). | Dated entries in `docs/state.md` under "Owner approvals", naming the human and the decision |
| Security owner | Review `docs/plan/threat-model.md` (including the §6 RLS dissent) and ADR-0001 D5–D7. Decide RISK-14 (encrypted tokens), RISK-12 (RLS deferral) and RISK-21 (outage grace). | Each recorded as approve, amend or reject |
| Identity administrator | Own RISK-01 (a Google suspension does not reach Keycloak). Plan RISK-13 (Keycloak version pin) and RISK-20 (MFA). | Named owner recorded. Staging checks are not part of A01. |
| Repository administrator | Schedule RISK-05: branch and tag protection, required checks, CODEOWNERS for **CO** paths (`docs/plan/F01.md` §2) | Dated plan. No GitHub change is made in A01. |

## Blocking decisions

These are taken from `docs/plan/A01-pr-draft.md`.

1. **Stack and toolchain. Blocks A02.**
   - Approve ADR-0001 D1, D2 and D4.
   - *Recommended: approve.*
   - Keep server-rendered Go templates as the fallback if A02 rejects the npm set.
2. **F01 data and API contract. Blocks A04.**
   - D3: UUID paths plus a display number; accept RISK-11.
   - X2: `reporter_principal_id`.
   - X10: team = department.
   - X4: an unmapped project is not rejected at intake.
   - The added endpoints and fields.
   - The status codes in F01.md §5–§6.
   - D7: accept RLS deferral, with SC-20 as the compensating test.
   - *Recommended: approve all as proposed.*
3. **Session and revocation. Blocks A03.**
   - D5: an opaque `__Host-` SameSite=Strict session, 30 min idle and 12 h absolute.
   - D6: 5-minute single-flight revalidation and a kill switch.
     - Storing encrypted tokens is a trust-boundary change (RISK-14).
     - The grace period during a Keycloak outage is bounded and never exceeds the target (RISK-21).
   - Name the identity owner for RISK-01.
   - *Recommended: approve, with the 15-minute target as a configurable placeholder.*

## After approval

1. A human commits the planning files and records the owner decisions in `docs/state.md`.
2. A02 starts only after A01 is accepted. Its GitHub issue number must be supplied, not inferred.
3. RISK-05, RISK-06 and RISK-19 must be complete first.
4. Next command: `/sd-build F01`, scoped to A02, run on a feature branch.

## Recovery

The planning work is uncommitted. To discard it:
1. Run `git status`.
2. Remove the new files listed in `docs/evidence/F01-A01.md` under "Files".
3. In `docs/state.md`, remove only the entry dated 2026-12-05. Keep any earlier edits.

## Limitations

- No tests or scans were executed. The only checks run were `scripts/check_kit.py` (structure only) and `git status`. Results are in `docs/evidence/F01-A01.md`.
- Licence, version and resource claims in ADR-0001 stay unverified until A02.
- The GitHub issue mapping has not been verified remotely.
- There is no security guarantee. ASVS 5.0.0 Level 2 is a target, and no compliance claim is made.
- Review-lead returned **READY FOR HUMAN REVIEW** after two passes. That is an agent review, **not an approval**.

## Implemented vs proposed

**Implemented:** nothing. **Proposed:** everything in `docs/plan/` and `docs/decisions/`.
