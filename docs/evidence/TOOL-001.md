# Slice evidence: TOOL-001 issue-scoped workflow commands

| Field | Value |
|---|---|
| ID | TOOL-001 (tooling). **No GitHub issue was supplied, and none is inferred.** |
| Origin | Owner Finding 3 on PR #41. The Product Owner accepted the proposal on 2026-12-05 and authorised a separate tooling PR after A01. |
| Proposal | `docs/proposals/TOOL-001-issue-scoped-workflows.md` (on `main` since PR #41 was merged) |
| Branch | `chore/tool-001-issue-scoped-workflows` |
| Base | `4b65aa8` (`main`, the PR #41 merge) |
| Candidate | The branch head after the commit that adds this file. The exact SHA is in the PR. |
| Reviewers | Agents: security-lead, review-lead. Human: the Product Owner reviewed `677a3fa` independently, under the interim single-maintainer model. An independent human reviewer is still to be nominated. |

## Scope and delegation

| Agent | Model (definition) | Role | Outcome |
|---|---|---|---|
| test-engineer | sonnet | Wrote the failing suite first (53 tests). Amended it after the lead's rulings (59), then added review regressions (73) and N1 regressions (77). | Each round failed until it was implemented, as expected |
| platform-engineer | sonnet | Implemented the script, the issue map, the skills, the template, check_kit, the README and the N1 fix | 77/77 pass |
| security-lead | opus | Independent review, read-only | Round 1: CHANGES REQUIRED (T-S1 to T-S8). Round 2: see the Review section. |
| review-lead | opus | Independent review, read-only | Round 1: CHANGES REQUIRED (T-R1 to T-R9). Round 2: see the Review section. |

**Files changed:**
- `scripts/sd_scope.py` (new)
- `scripts/tests/test_sd_scope.py` (new)
- `docs/issues.md` (new; the owner-verified issue map)
- `.claude/skills/sd-build`, `sd-review` and `sd-close` `SKILL.md`
- `templates/evidence.md`
- `scripts/check_kit.py`
- `README.md` (lines 20–21)
- `.gitignore` (adds `__pycache__/`, so running the tests does not trip the protected `scripts/tests/` path)
- this file

**Unchanged:**
- `.claude/agents`: the model counts (opus 3, sonnet 4, haiku 1) are enforced by check_kit
- sd-plan, sd-resume and sd-release
- `CLAUDE.md` and `FIRST-SESSION.md`

**How each owner requirement is met:**

| Owner requirement | Implementation | Tests |
|---|---|---|
| Validate the milestone and item identifiers; reject ambiguous or malformed input | A strict positional CLI that fully matches `F\d\d` and `A\d\d`. Invalid input is printed as `<invalid>` and never echoed back. The skills validate the tokens before running any command. | ArgumentRejectTests |
| The item belongs to the milestone | Parsed from `docs/backlog.md` at the trusted base | Unknown-milestone and not-in-milestone tests |
| Predecessor acceptance | The immediately preceding backlog item must appear in `Accepted slices` in `docs/state.md` at the trusted base (`git merge-base HEAD main`) | Predecessor tests; committed and working-tree forgery tests |
| Never infer issue numbers | The item must have a row in `docs/issues.md` at the trusted base. Only the owner adds rows. | Issue-row tests |
| Prevent implementation outside the issue | `check-diff`, which uses only the trusted base and runs `--no-renames`. Permitted globs come from the item's evidence file, and unsafe globs are rejected. It also applies the PROTECTED and GUARDED path classes, ignored `.claude` files, the `Accepted slices` line guard and the branch-name checks. | CheckDiffRejectTests; rename, base, glob and guarded tests |
| Separate evidence per issue | `docs/evidence/<Fxx>-<Ayy>.md`. Other items' evidence files are PROTECTED. The skills require appending. | Evidence tests |
| Preserve model assignments and security restrictions | No agent changes. `disable-model-invocation: true` is kept. No `allowed-tools` added. check_kit is extended, never relaxed. | check_kit |
| Never merge or approve | The skill text keeps "No merges", "No approval, commit or merge" and "Never patch during review" | Review |
| Update validation and documentation | check_kit checks the new script, the issue map, the skill argument hints and the template section. The README is updated. | check_kit |

## Deviations and narrowing (review-lead T-R8, security-lead T-S6)

- **The proposal's "Milestone approved" check** is enforced through the predecessor chain instead. The first item of a milestone needs the last item of the previous milestone to be accepted. For F01, A02 needs A01, which is the architecture approval.
- **Item preconditions**, such as Phase 0 governance for A02, are **not** checked by the script. They remain human gates.
- **Hardening beyond the brief, ruled by the lead:**
  - governing files are read from the trusted merge-base;
  - `check-diff` takes the accepted set from the base;
  - a GUARDED path class;
  - git's fsmonitor is disabled.
- **The governance checklist** (a Phase 3 deliverable) was briefly committed to this branch by mistake and then removed (T-R2, T-S8). It is now delivered to the owner outside the repository. On the Product Owner's decision (2026-12-05, Option A), the branch was rebuilt: one clean commit on `main` with content byte-identical to the reviewed candidate, pushed with an explicit force-with-lease. The removed commit is no longer an ancestor of the branch.

## Verification

| Case | Command | Expected | Actual | Status |
|---|---|---|---|---|
| Failing baseline | `python3 -m unittest discover -s scripts/tests`, before the script existed | All tests fail | Ran 53 tests, failures=68 (subtests counted); every failure was the missing file | PASS (red first) |
| Suite | `PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s scripts/tests` | All tests pass | Ran 77 tests, OK | PASS |
| Suite with TOOL-002 | Same | All tests pass | Ran 94 tests, OK (17 TOOL-002 tests in two rounds; see [TOOL-002.md](TOOL-002.md)) | PASS |
| Kit | `python3 scripts/check_kit.py` | PASS | `PASS 8 agents, 6 workflows (3 issue-scoped), 17 requirements, 8 slices and core files. Static checks only.` | PASS |
| Real repository | `python3 scripts/sd_scope.py build F01 A02` | REJECT until A01 is accepted on `main` | `REJECT predecessor F01/A01 not accepted` (exit 2) | PASS |
| Malformed input | `python3 scripts/sd_scope.py build F01 'A02;id'` | REJECT, without echoing the input | `REJECT item token <invalid>; expected A[0-9]{2}` (exit 2) | PASS |
| Secret scan, SAST, CI | — | — | No CI exists until A02 | NOT RUN |

## Review

Round 1 found two Highs (renames; a base chosen by the caller) and several Mediums and Lows. The lead's rulings R1–R9 resolved them.

| Finding | Ruling | Round 2 disposition |
|---|---|---|
| T-R1, T-S1: renames hide protected files | R1: `--no-renames` on every diff | Resolved (both) |
| T-R3, T-S2: base chosen by the caller | R2: base must be `merge-base HEAD main`; `base` reported in the JSON output | Resolved (both) |
| T-S3: governing files read from the branch | R3: backlog, issue map and state read at the trusted base | Resolved |
| T-R6: `Accepted slices` taken from HEAD | R3, plus the base/HEAD/worktree line guard | Resolved by mapping |
| T-R5, T-S4: agent widens its own globs | R4: reject empty, `**`, placeholder and first-segment wildcards; `globs` reported; sd-review compares them with the brief (R8) | Resolved (T-S4); by mapping (T-R5) |
| T-S5: incomplete protected list | R5 | Resolved; round 2 N1 extended it (below) |
| T-S7: fsmonitor | R6: `-c core.fsmonitor=false` on every git call | Resolved |
| T-R4: weak tests | R7: exact-reason assertions, branches that pass the branch check | Resolved |
| T-R7, T-S6: step order, README overstated | R8: skill steps reordered, README reworded | Resolved (T-S6); by mapping (T-R7) |
| T-R9: check_kit negative tests; placeholder glob | R4 rejects the placeholder. check_kit negative tests were **not** added; check_kit stays a static presence check. | Resolved by mapping; gap recorded |
| T-R8: narrowing not recorded | Recorded under Deviations | Resolved |
| T-R2, T-S8: checklist published | R9: removed from the tree | Partial: history decision with the owner |

Round 2 verdicts:
- **security-lead: ACCEPTABLE.** It raised one new Medium, **N1**: nested `.claude` directories and `CLAUDE.local.md` were not protected, and ignored files were checked only under the root `.claude`. N1 is fixed:
  - any path containing a `.claude` directory at any depth, or named `CLAUDE.local.md`, is PROTECTED;
  - the ignored-file listing uses `:(glob)**/.claude/**` and `:(glob)**/CLAUDE.local.md`.

  Four regression tests cover N1. The lead also probed genuinely ignored nested files by hand. As security-lead advised, N1 did not get another full review round.
- **review-lead: INCOMPLETE on traceability only.** The code needed no change. The table above supplies the mapping, and the Low wording and residual-risk items are applied below.

## Residual risks

- `check-diff` runs locally, under the agent's control. An agent with Bash can move local refs such as `main`. It is therefore a guard rail, not a control. The real controls are CODEOWNERS on `.claude/` and `scripts/`, the `main` ruleset, and a CI job that runs `check-diff` against the protected `origin/main` (proposed for A02).
- The lead declares the permitted paths. The script only requires a literal first path segment and rejects `**`; with `fnmatch`, `*` also matches `/`, so `docs/*` covers every non-protected file under `docs/`. Whether the globs match the approved brief is a review judgement: sd-review compares the `globs` output with the brief.
- The shell-injection defence in the skills relies on the model validating the tokens. The script validates them again. Permission prompts must stay on.
- Staged-only changes were missed until TOOL-002 (owner finding, fixed in this PR; see [TOOL-002.md](TOOL-002.md)).
- Changes hidden with `--skip-worktree` or `--assume-unchanged` are not detected.
- An ignored `.claude/settings.local.json` (Claude Code writes it when a permission choice is saved) makes check-diff fail with PROTECTED whether or not it changed. This is intended (R5); the user removes or relocates the file before running the gate.
- The real repository cannot pass the gate for A02 until A01 acceptance is recorded in `docs/state.md` on `main`.

## Operations

| Item | Detail |
|---|---|
| Rollback | Revert the PR. This restores the single-argument skills. |
| Acceptance | **Not accepted.** A human reviews and merges. |
| Next action | Human review. Do not run `/sd-build F01 A02` until this PR is merged and A01 acceptance is on `main`. |
