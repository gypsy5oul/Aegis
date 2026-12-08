# Evidence: PR #46, operating-model proposal (GOV-02) and Phase 0 runbook corrections (GOV-03, GOV-04)

| Field | Value |
|---|---|
| IDs | GOV-02 (proposal), GOV-03 (fail-closed CODEOWNERS check), GOV-04 (compliance separate from readiness). **No GitHub issue was supplied, and none is inferred.** PR #46 is the tracking item. |
| Origin | The client's operating-model request (2026-12-07) and the delegated architect's review of PR #46 at `af6956f` (2026-12-08), as relayed by the client. |
| Branch | `gov/operating-model` |
| Base | `main` at `5ba5afd` |
| Code candidate | `eea38dc` (runbook, harness and CODEOWNERS proposal). Later commits change documentation only. |
| Reviewers | Agents: security-lead and review-lead (see Reviews). Human: pending. |

## What changed (2026-12-08)

**GOV-03.** P0-5 in `docs/governance/apply-phase0.sh` works as follows:
- It resolves `main` to one commit SHA and reads the git tree at that commit. It does not use the contents API.
- It is OK only when all of these hold:
  - `.github/CODEOWNERS` and `docs/governance/CODEOWNERS.proposed` are unique regular blobs (mode `100644`) with valid 40-hex SHAs;
  - the two SHAs are equal, and equal to the reviewed pin `EXPECTED_CODEOWNERS_BLOB`;
  - `codeowners/errors` at that commit returns exactly one JSON object with an explicit, empty `errors` array.
- Every other response is non-compliant: no CODEOWNERS entry gives MANUAL, and anything else gives REVIEW. That covers a failed read, malformed, null or multi-value JSON, a truncated tree, a symlink, an executable or submodule entry, a duplicate entry, or a mismatch with the pin.

**GOV-04.** Readiness is reported as RDY rows, separate from configuration compliance:
- repository Actions, environment and Dependabot secrets: counts only, RISK-06 B4;
- self-hosted runners: RISK-06 B1;
- unreadable or malformed inventory: UNKNOWN;
- two attestation rows: cloud OIDC trust (RISK-06 B7) and RISK-06 Part A.

Secret values are never fetched. Secret names and environment names are never printed or stored. Two summary lines follow every completed run: `CONFIGURATION COMPLIANCE: …` and `IMPLEMENTATION READINESS: NOT ESTABLISHED`. **Exit 0 means configuration compliance only.** The exit-code contract is unchanged: 0 compliant, 1 abort, 2 non-compliant, 3 only UNSUPPORTED rows (not a pass), 64 usage. RDY rows never change the exit code.

**Lockstep rule.** `CODEOWNERS.proposed`, `.github/CODEOWNERS` and `EXPECTED_CODEOWNERS_BLOB` change together in one reviewed PR. The harness checks that the pin equals `git hash-object docs/governance/CODEOWNERS.proposed`.

**Placement order for the administrator.**
1. Wait until this PR is merged.
2. Copy `docs/governance/CODEOWNERS.proposed` from `main`, **byte for byte**, to `.github/CODEOWNERS`, in a human-authored PR.

Copying the PR #45 text, or changing any byte (including the trailing newline), gives P0-5 REVIEW.

## Commits (test first)

| Step | Commit | Harness result | Who ran it |
|---|---|---|---|
| GOV-03/04 red | `171d230` | `passed=362 failed=134` (the 218 earlier assertions all passing) | test-engineer |
| GOV-03/04 green | `fc0a714` | `passed=496 failed=0` | platform-engineer, then the delivery lead independently |
| Review-fix red | `6848d0f` | `passed=594 failed=382`; failures only in the intended groups | test-engineer, then the delivery lead independently |
| Review-fix green | `eea38dc` | `passed=977 failed=0`, no SKIP | platform-engineer, then the delivery lead independently |

**Why the review-fix totals differ (976 at red, 977 at green).** `eea38dc` also changed the harness. Per `git diff --stat 6848d0f eea38dc -- docs/governance/test-apply-phase0.sh`, 2 lines were added and 6 removed:
- aa13 was corrected. It had required an ATTEST row starting with "RISK-06 B7", which contradicted x1, x3 and aa5; it now checks that the OIDC row cites B7.
- **aa14 was added**: exactly two ATTEST rows. This is the extra assertion.
- Two legacy contents-API fixture lines and their comment were removed, as planned at the red step.

No other assertion changed.

Every run was `env -i PATH=/usr/bin:/bin HOME=/tmp bash docs/governance/test-apply-phase0.sh`, with a stubbed `gh`. Every run had a WRITE-ATTEMPT count of 0.

## Checks at the code candidate `eea38dc`

| Check | Result |
|---|---|
| `bash -n` on both scripts | clean |
| Governance harness | `passed=977 failed=0`, WRITE-ATTEMPT 0, no SKIP; pty cases ran |
| `python3 -m unittest discover -s scripts/tests` | 94 tests, OK |
| `python3 scripts/check_kit.py` | PASS |
| Pin consistency | `EXPECTED_CODEOWNERS_BLOB` = `git hash-object docs/governance/CODEOWNERS.proposed` = `3c27bf0acd12081528efefa631b57565db941bc3` |
| ShellCheck | **Not executed.** It is not installed, and no approved source was used. Effect: there is no static-analysis lint of either script. |
| `--apply` against GitHub | **Not run** (instruction). The harness covers two parts only. Group ag runs `--apply` against a fully compliant fixture, where nothing needs writing (one summary, exit 0). Group j tests successful writes only at function level, with `gh` replaced by a shell function. A write path accepted by a GitHub-like server has never been run. |
| Live invocations from the agent session | Four, all recorded in docs/state.md; see the list below this table. None was run after the 2026-12-08 dry run. |

**Live invocations from the agent session:**
- **Two read-only dry runs**, on 2026-12-07 and 2026-12-08. Both went through a shim that refuses every `gh` write. They are recorded as deviations for the owner to ratify.
- **One `--apply` run**, on 2026-12-07, through the same shim. It was refused before any API call (exit 1, no effect).
- **One stray, authenticated, read-only `gh api user` call**, made during script hardening. It is recorded as an incident.

## Reviews

| Reviewer | Revision | Verdict |
|---|---|---|
| security-lead (GOV-03/GOV-04) | `fc0a714` | ACCEPTABLE, static review only. Medium F1 (symlink) and F2 (self-referential baseline); Low F3–F9. The `eea38dc` re-review confirmed F1, F2, F4, F5 and F6 resolved. F3, F8 and F9 were addressed per the delivery lead but not re-confirmed by security-lead. F7 is covered by harness groups y and ag. |
| review-lead (complete PR) | `895d7af` | NOT ACCEPTABLE: H1, H2, M1–M8, L1–L9. Addressed in `d0a6c7a`, `6848d0f`, `eea38dc` and `3a92030`; L9 is pre-existing and left as is. |
| review-lead (complete PR, re-review) | `3a92030` | NOT ACCEPTABLE, no Critical or High. The code candidate `eea38dc` looks sound. Medium M-a to M-d and Low L-1 to L-8 are documentation and evidence findings, addressed in `eedd8a4` and `6568df8`, except L-7 and L-8 (listed below). |
| security-lead (runbook re-review and `--apply` clearance) | `eea38dc` | **ACCEPTABLE.** No Critical, High or Medium. F1, F2, F4, F5, F6 and M1 are confirmed resolved, and M6 is acceptable. Five Low findings: N1–N4 are listed below, and N5 (this table) is fixed. **`--apply` is cleared, as a review input only, for the script exactly as at `eea38dc`, under the preconditions below.** |
| review-lead (focused re-check of documentation changes) | `6568df8` | **ACCEPTABLE (ready for human review).** No Critical or High findings. Medium P-1 (push authority not recorded) and Low L-a and L-b were addressed in `1034fd3`. L-c (removed text remains in branch history) is an owner decision. |

## `--apply` preconditions (security-lead, 2026-12-08, script at `eea38dc`)

The script's blob at `eea38dc` is `abe2479866d650bb8b596718132d93d3069e16ee`. No file under `docs/governance/` changed after `eea38dc` (`git diff eea38dc HEAD -- docs/governance/` is empty at the time of recording). Whether and when to apply is the owner's decision.

1. **Script revision.** Run it from a clean checkout where `git diff --quiet eea38dc -- docs/governance/apply-phase0.sh` succeeds. Record the commit and the script's blob SHA.
2. **Who and where.**
   - The administrator runs it by hand, in their own interactive terminal, authenticated as the repository owner, outside any agent session or container. The script's guards prevent accidents; they are not a security boundary.
   - Nobody edits these settings in the UI while it runs.
3. **Dry run first, immediately before, in the same environment.** It must show:
   - the expected account and repository ID, with no ABORT or refusal;
   - an "other rulesets left untouched" list that the administrator recognises;
   - only the expected WOULD lines:
     - create or update the two Phase 0 rulesets, each with an empty bypass list and an empty exclude list;
     - enable secret scanning and push protection;
     - vulnerability alerts and private vulnerability reporting;
     - auto-merge off;
     - the Actions permissions, selected-actions, workflow-token and fork-approval settings;
   - no DELETE;
   - no P0-4 REVIEW or UNKNOWN row.
4. **Workflows.** No workflow on `main` may depend on an action that is not owned by GitHub; the new policy would block it.
5. **Reading the result.**
   - The re-check exits 2 while P0-5 is MANUAL or REVIEW. P0-5 can be OK only after this PR and the CODEOWNERS PR are merged, with blob `3c27bf0acd12081528efefa631b57565db941bc3`.
   - Exit 3 means UNSUPPORTED rows, and each needs UI evidence.
   - **Neither exit 2 nor exit 3 is a pass.** The P0-8 push probe stays a manual step.
6. **Stop conditions.** If anything outside point 3 appears, stop and escalate. Keep saved dry-run output private.

## Open Low items (not fixed in this PR)

- **review-lead L-7:** the `--help` exit-code table does not say that `--apply` exits with the code of its final `--verify` re-check (behaviour in apply-phase0.sh, `apply` case).
- **security-lead N1:** empty and whitespace-only response bodies are not tested. Reading the code, they fail closed.
- **security-lead N2:** other files that look like CODEOWNERS (a different case or location) are not flagged. The impact is limited while code-owner review stays off (D-A).
- **security-lead N3:** the pin is only as trusted as the script revision that runs it. This is covered by precondition 1.
- **security-lead N4 (pre-existing):** a malformed 200 body on three read-backs during `--apply` aborts the run with exit 1 before the `--verify` re-check. Only tightening writes would have happened by then.
- **review-lead L-8:** the harness still sets up one dead contents-API fixture. `hasnt` checks only stdout, so the canary-name checks v3, aa9 and ab2 do not check stderr (u2 does).

## Rollback

- **This PR changes no setting and no runtime behaviour.** To roll back, revert the PR's merge commit.
- **The runbook only acts when the administrator runs `--apply`.** To undo applied settings, delete the two rulesets `aegis-main-phase0` and `aegis-tags-v-phase0` in Settings → Rules. Reverse the code-security and Actions settings in the UI, using the earlier values the script shows in its "was …" text and in the administrator's saved dry-run output.
- **If the CODEOWNERS pin blocks a legitimate change,** update the proposal, `.github/CODEOWNERS` and the pin together in one reviewed PR. Never edit the pin alone.

## Public-evidence check

This file contains no secrets, credential values or personal data. It contains no private infrastructure details and no production-specific security findings. The private findings were given to the owner outside the repository.
