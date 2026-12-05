# Slice evidence: TOOL-002 check-diff misses staged-only changes

| Field | Value |
|---|---|
| ID | TOOL-002 (tooling defect in TOOL-001). **No GitHub issue was supplied, and none is inferred.** |
| Origin | The Product Owner's independent review of TOOL-001 at `677a3fa` (2026-12-05). The defect was reproduced independently. |
| Branch | `chore/tool-001-issue-scoped-workflows` (shipped in the TOOL-001 PR, on the owner's instruction) |
| Base | `9325914` (TOOL-001, rebuilt on `main` `4b65aa8`) |
| Commits | `89395da`: tests, red. `66ea2dc`: fix. |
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
| Staged protected modification, working tree restored | index vs base | `test_staged_protected_modification_restored_worktree` | **FAIL** (PASS returned) |
| Staged protected deletion, content restored | index vs base, and untracked | `test_staged_protected_deletion_restored_worktree` | Passed (untracked listing) |
| Staged protected rename | index vs base (both sides), and untracked | `test_staged_protected_rename` | Passed (untracked listing) |
| Staged out-of-scope modification | index vs base, and unstaged | `test_staged_out_of_scope_modification_restored_worktree` | **FAIL** (PASS returned) |
| Legitimate staged in-scope changes | — | `test_staged_in_scope_change_passes`, `test_staged_in_scope_change_restored_worktree_passes` | Passed (guard) |
| Committed, untracked, protected-ignored, renames | unchanged sources | existing TOOL-001 tests | Passed |

Each test asserts the git state it depends on, using `git diff --cached`, `git diff`, `git status --porcelain` or a file-existence check, so none of them passes vacuously. Two of the six tests were genuinely red before the fix. The other four guard against regressions, and the table states this rather than claiming they were red.

## Verification

| Case | Command | Result | Status |
|---|---|---|---|
| Red first | `PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s scripts/tests` at `89395da` | Ran 83 tests, failures=2: the two cases marked FAIL above | PASS (red first) |
| Suite | Same command at `66ea2dc` | Ran 83 tests, OK | PASS |
| Kit | `python3 scripts/check_kit.py` | `PASS 8 agents, 6 workflows (3 issue-scoped), 17 requirements, 8 slices and core files. Static checks only.` | PASS |
| Agent models | `git diff origin/main -- .claude/agents` | empty | PASS |

## Review

REVIEW_PLACEHOLDER

## Operations

| Item | Detail |
|---|---|
| Rollback | Revert `66ea2dc`. This reopens the defect, so revert it only together with TOOL-001. |
| Acceptance | **Not accepted.** A human reviews and merges. |
