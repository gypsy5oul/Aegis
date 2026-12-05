# F01 / A01 operator summary

*The first draft was written by docs-editor from the planning files. The lead checked it against the sources and updated it on 2026-12-05 with the Product Owner's decisions.*

## What this is

This is the planning package for backlog F01/A01 "Approve architecture and threat model".

| Item | State |
|---|---|
| GitHub issues | F01 tracking **#33**, A01 **#1**, A02 **#3**. The owner verified these mappings. |
| Owner decisions | The **Product Owner approved ADR-0001 D1–D7 with corrections on 2026-12-05** (D7 for F01 only). The corrections have been applied. |
| A01 | **Not yet accepted.** That needs human review and merge of the planning PR, plus the owner's acceptance entry in `docs/state.md`. |
| Implementation | **Nothing is implemented, and no code exists.** |

## Task steps by role

| Role | Steps | Expected result |
|---|---|---|
| Product Owner | 1. Review the planning PR. 2. Confirm or amend the items "not explicitly covered" in the ADR-0001 Decision record. 3. Assign named humans to the risk-owner roles in `docs/plan/risks.md`. 4. After merge, record "A01 accepted" in `docs/state.md`. | Dated owner entries in `docs/state.md` |
| Security owner | Review F01.md §5.6 (revalidation concurrency), §5.7 (telemetry), §5.8 (audit vs security events) and threat-model.md. Set the telemetry alert thresholds before pilot. | Review recorded on the PR |
| Identity administrator | Own RISK-01: a Google suspension → Keycloak **end-to-end test before pilot**. Own RISK-13 (Keycloak version pin), RISK-20 (MFA) and RISK-22 (back-channel logout evaluation before production). | Named owner and test plan |
| Repository administrator | RISK-05: branch and tag protection, required checks, CODEOWNERS for the **CO** paths in F01.md §2 | Proven by GATE (a)–(d) during A02 |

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

## After approval

1. A human merges the planning PR. The owner records A01 as accepted.
2. Complete the A02 preconditions listed in `docs/plan/A01-pr-draft.md` under "Remaining work".
3. In a fresh Opus session, on a new branch for issue #3, run `/sd-build F01` scoped to A02.

## Recovery

This is documentation only. To roll back, revert the planning commits or the PR merge commit.

## Limitations

- No tests or scans were executed. Only `scripts/check_kit.py` (structure only) and git status checks were run.
- Licence and version claims stay unverified until A02.
- There is no security guarantee. ASVS 5.0.0 Level 2 is a target, and no compliance claim is made.
- Agent reviews are **not approvals**.
