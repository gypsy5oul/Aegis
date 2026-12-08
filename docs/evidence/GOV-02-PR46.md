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

## Commits (test first)

| Step | Commit | Harness result | Who ran it |
|---|---|---|---|
| GOV-03/04 red | `171d230` | `passed=362 failed=134` (the 218 earlier assertions all passing) | test-engineer |
| GOV-03/04 green | `fc0a714` | `passed=496 failed=0` | platform-engineer, then the delivery lead independently |
| Review-fix red | `6848d0f` | `passed=594 failed=382`; failures only in the intended groups | test-engineer, then the delivery lead independently |
| Review-fix green | `eea38dc` | `passed=977 failed=0`, no SKIP | platform-engineer, then the delivery lead independently |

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
| `--apply` against GitHub | **Not run** (instruction). The successful-apply path is covered only by the stub harness (group ag). |
| Live dry runs | Two read-only dry runs from the agent session, on 2026-12-07 and 2026-12-08, through a shim that refuses every `gh` write. They are recorded in docs/state.md as deviations for owner ratification. None was run after that. |

## Reviews

The outcomes are recorded in docs/state.md (2026-12-08). Each verdict names the revision it covers.

## Rollback

- **This PR changes no setting and no runtime behaviour.** To roll back, revert the PR's merge commit.
- **The runbook only acts when the administrator runs `--apply`.** To undo applied settings, delete the two rulesets `aegis-main-phase0` and `aegis-tags-v-phase0` in Settings → Rules. Reverse the code-security and Actions settings in the UI, using the earlier values the script shows in its "was …" text and in the administrator's saved dry-run output.
- **If the CODEOWNERS pin blocks a legitimate change,** update the proposal, `.github/CODEOWNERS` and the pin together in one reviewed PR. Never edit the pin alone.

## Public-evidence check

This file contains no secrets, credential values or personal data. It contains no private infrastructure details and no production-specific security findings. The private findings were given to the owner outside the repository.
