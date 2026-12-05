# Slice evidence: TOOL-002 check-diff misses staged-only changes

| Field | Value |
|---|---|
| ID | TOOL-002 (tooling defect in TOOL-001). **No GitHub issue was supplied, and none is inferred.** |
| Origin | The Product Owner's independent review of TOOL-001 at `677a3fa` (2026-12-05). The defect was reproduced independently. |
| Branch | `chore/tool-001-issue-scoped-workflows` (shipped in the TOOL-001 PR, on the owner's instruction) |
| Base | `9325914` (TOOL-001, rebuilt on `main` `4b65aa8`) |
| Commits | Round 1: `89395da` (tests, red), `66ea2dc` (fix). Round 2: `ef2c6f1` (tests, red), `a6085e5` (fix). |
| Reviewers | Agent: security-lead, a focused review (see Review). Human: pending. |

## Defect

`changed_files()` in `scripts/sd_scope.py` built its list from four sources:
- base → working tree;
- `base...HEAD`;
- untracked files;
- ignored `.claude` and `CLAUDE.local.md` files.

A change that was staged while the working tree was restored to the base's content showed up in none of them. In that case `check-diff` passed with a staged edit to a protected file (`CLAUDE.md`) or to an out-of-scope file, and the edit would then be committed.

## Fix

`changed_files()` now also takes two more sources:
- `git diff --cached --no-renames --name-only -z BASE --`, which compares the index with the trusted base. This is the form the owner required.
- `git diff --no-renames --name-only -z --`, which compares the working tree with the index (unstaged changes).

Nothing else changes:
- the existing committed, base → working tree, untracked and protected-ignored sources;
- trusted-base validation;
- `--no-renames` on every diff, with no `--diff-filter`, so deleted paths and both sides of a rename are listed;
- the `core.fsmonitor=false` helper.

## Owner requirement → test

| Requirement | Source in `changed_files()` | Test (`StagedOnlyTests`) | Before the fix |
|---|---|---|---|
| Staged protected modification, working tree restored | index vs base and index vs working tree; either one alone detects it (security-lead F4) | `test_staged_protected_modification_restored_worktree` | **FAIL** (PASS returned) |
| Staged protected deletion, content restored | index vs base, and untracked | `test_staged_protected_deletion_restored_worktree` | Passed (untracked listing) |
| Staged protected rename | index vs base (both sides), and untracked | `test_staged_protected_rename` | Passed (untracked listing) |
| Staged out-of-scope modification | index vs base and index vs working tree; either one alone detects it | `test_staged_out_of_scope_modification_restored_worktree` | **FAIL** (PASS returned) |
| Legitimate staged in-scope changes | — | `test_staged_in_scope_change_passes`, `test_staged_in_scope_change_restored_worktree_passes` | Passed (guard) |
| Committed, untracked, protected-ignored, renames | unchanged sources | existing TOOL-001 tests | Passed |
| The owner's exact staged command is called | index vs base | `test_staged_diff_against_trusted_base_is_called` (git-wrapper log) | Passed (pins the command; added in round 2, F4) |

Each test asserts the git state it depends on, using `git diff --cached`, `git diff`, `git status --porcelain` or a file-existence check, so none of them passes vacuously. Two of the six tests were genuinely red before the fix. The other four guard against regressions, and the table states this rather than claiming they were red.

## Round 2: findings from the focused review

security-lead reviewed `66ea2dc` and returned **CHANGES REQUIRED**. The lead reproduced each finding with a failing test (`ef2c6f1`: 94 tests, 10 failing) before fixing it in `a6085e5`.

| ID | Severity | Finding | Fix | Tests |
|---|---|---|---|---|
| F1 | **High** | A staged edit to the `Accepted slices` line, with the working tree restored, passed. The same was true for a staged deletion of `docs/state.md`. | The line guard also compares the index copy. An unreadable index copy fails closed. | `test_staged_accepted_slices_line_restored_worktree`, `test_staged_state_deletion_fails_closed` |
| F2 | Medium | Protected files hidden by ignore rules (a nested `CLAUDE.md`, a test module, a protected literal) were not listed. | The ignored-file pathspecs are built from the protected and guarded classes. Nested `.gitignore` and `.gitattributes` files are GUARDED. | Four `test_ignored_*` tests, each asserting `git check-ignore` first |
| F3 | Medium | A nested repository or a gitlink hid its contents, including under `diff.ignoreSubmodules=all`. | `NESTED-REPO` for a nested repository; `GITLINK` for any mode-160000 entry in the index or HEAD; submodule ignore settings overridden | `test_untracked_nested_repo_rejected`, `test_staged_gitlink_rejected_even_with_ignore_submodules` |
| F4 | Low | No test pinned the owner's `--cached` command, and the attribution in the table above was wrong. | Test added; table corrected | `test_staged_diff_against_trusted_base_is_called` |
| F5 | Low | The caller's `GIT_INDEX_FILE` and other `GIT_*` variables could steer git, and a tag named `main` could steer the base. | git runs without `GIT_*` variables and with `core.untrackedCache=false`. The merge-base is taken against `refs/heads/main`. | `test_git_index_file_env_ignored`, `test_main_tag_does_not_steer_base` |

**Accepted deviation:** the owner's `--cached` command keeps its exact form, with no `--ignore-submodules` flag. `-c diff.ignoreSubmodules=none` on every git call covers it, and the GITLINK check does not depend on any diff.

**Operating note:** ignored `__pycache__` files under `scripts/tests/` are now PROTECTED. This fails closed, because an unchecked `.pyc` could stand in for a test module. Run the suite with `python3 -B` or `PYTHONDONTWRITEBYTECODE=1`.

## Verification

| Case | Command | Result | Status |
|---|---|---|---|
| Red first | `PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s scripts/tests` at `89395da` | Ran 83 tests, failures=2: the two cases marked FAIL above | PASS (red first) |
| Suite | Same command at `66ea2dc` | Ran 83 tests, OK | PASS |
| Round 2, red first | Same command at `ef2c6f1` | Ran 94 tests, failures=10 (F1, F2, F3, F5) | PASS (red first) |
| Round 2 suite | Same command at `a6085e5` | Ran 94 tests, OK | PASS |
| Real repository | `python3 scripts/sd_scope.py build F01 A02` | `REJECT predecessor F01/A01 not accepted` (exit 2), until PR #42 merges | PASS |
| Kit | `python3 scripts/check_kit.py` | `PASS 8 agents, 6 workflows (3 issue-scoped), 17 requirements, 8 slices and core files. Static checks only.` | PASS |
| Agent models | `git diff origin/main -- .claude/agents` | empty | PASS |

## Review

REVIEW_PLACEHOLDER

## Residual risks (recorded, not fixed)

- `check-diff` checks the net tree at a single moment. A protected change that is committed and then reverted stays in history, and `git stash pop` after a PASS brings changes back. A CI job running against the protected `origin/main` covers both (proposed for A02).
- The TOOL-001 residual risks still apply: the check is a local guard rail, local refs can be moved, and skip-worktree and assume-unchanged are not covered.

## Operations

| Item | Detail |
|---|---|
| Rollback | Revert `a6085e5` and `66ea2dc`. This reopens the defects, so revert them only together with TOOL-001. |
| Acceptance | **Not accepted.** A human reviews and merges. |
