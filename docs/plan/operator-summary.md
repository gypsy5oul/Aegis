# F01 / A01 operator summary

*The first draft was written by docs-editor from the planning files. The lead checked it against the sources and updated it on 2026-12-05 with the Product Owner's decisions.*

## What this is

This is the planning package for backlog F01/A01 "Approve architecture and threat model".

| Item | State |
|---|---|
| GitHub issues | F01 tracking **#33**, A01 **#1**, A02 **#3**, A03 **#2**, A04 **#4**. The owner verified these mappings. |
| Owner decisions | The **Product Owner approved ADR-0001 D1–D7 with corrections on 2026-12-05** (D7 for F01 only). A second review the same day gave the package **conditional approval**: it approved D8, the API contract and endpoints, the kill-switch design and `aegis_admin` in principle, accepted RISK-24, and approved ID-token storage subject to key management and retention. Findings 1–3 of that review have been applied. In a third review the owner accepted the architecture in principle, accepted the governance plan and TOOL-001 (as a proposal), rejected the unfenced `subject_mismatch` exception, and accepted §5.9 with corrected retention wording. |
| A01 | **Not yet accepted.** That needs human review and merge of the planning PR, plus the owner's acceptance entry in `docs/state.md`. |
| Implementation | **Nothing is implemented, and no code exists.** |

## Task steps by role

| Role | Steps | Expected result |
|---|---|---|
| Product Owner | 1. Give the final confirmation on PR #41. 2. Confirm or amend the items still "not explicitly covered" in the ADR-0001 Decision record, including F01.md §5.9 (key management and retention). 3. Approve the TOOL-001 implementation in its separate PR after A01. 4. Decide reviewer and code-owner roles (github-governance.md P0-7). 5. Assign named humans to the risk-owner roles in `docs/plan/risks.md`. 6. After merge, record "A01 accepted" in `docs/state.md`. | Dated owner entries in `docs/state.md` |
| Security owner | Review F01.md §5.6–§5.6.1 (revalidation concurrency and lease fencing), §5.7 (telemetry), §5.8 (audit vs security events), §5.9 (token keys and retention) and threat-model.md. Set the telemetry alert thresholds before pilot. | Review recorded on the PR |
| Identity administrator | Own RISK-01: a Google suspension → Keycloak **end-to-end test before pilot**. Own RISK-13 (Keycloak version pin), RISK-20 (MFA) and RISK-22 (back-channel logout evaluation before production). | Named owner and test plan |
| Repository administrator | Follow `docs/plan/github-governance.md`. **Phase 0 before A02:** protect `main` and tags, turn on secret scanning and push protection, set Actions to read-only, add CODEOWNERS and require code-owner review (RISK-05a). **Phase 1 during A02:** mark the CI checks required immediately after the A02 workflow merges. **Phase 2:** run GATE (a)–(e) (RISK-05b). | Recorded in `docs/evidence/F01-A02.md` |

## Approved session parameters

| Parameter | Value |
|---|---|
| Idle timeout | 30 min |
| Absolute timeout | 12 h |
| Revalidation interval | 5 min |
| Maximum revocation target | 15 min |

- Refresh tokens are stored encrypted on the server side.
- Emergency revocation is mandatory.
- The grace period is measured from the last **successful** validation, and failed refreshes never extend it.
- The refresh timeout, clock-skew bound, lease length, backoff and similar operational values are **provisional until integration testing**.

## After approval

1. A human merges the planning PR. The owner records A01 as accepted.
2. The repository administrator completes Phase 0 of `docs/plan/github-governance.md`.
3. The owner adopts or waives TOOL-001 (issue-scoped commands).
4. In a fresh Opus session, on a new branch for issue #3, run `/sd-build F01 A02` (if TOOL-001 is adopted) or `/sd-build F01` scoped to A02.

## Recovery

This is documentation only. To roll back, revert the planning commits or the PR merge commit.

## Limitations

- No tests or scans were executed. Only `scripts/check_kit.py` (structure only) and git status checks were run.
- Licence and version claims stay unverified until A02.
- There is no security guarantee. ASVS 5.0.0 Level 2 is a target, and no compliance claim is made.
- Agent reviews are **not approvals**.
