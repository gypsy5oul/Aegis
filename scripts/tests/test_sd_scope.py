"""Tests for scripts/sd_scope.py (TOOL-001). Standard library only.

Each test builds a small temporary git repository and runs the real script
through subprocess with that repository as cwd.
"""
import ast
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

SCRIPT = os.path.abspath(
    os.path.join(os.path.dirname(__file__), "..", "sd_scope.py"))

BACKLOG = """# Backlog

## F01 First milestone
- A01 | first item
- A02 | second item
- A03 | third item
- A04 | fourth item
- A05 | fifth item without an issue row

## F02 Second milestone
- A06 | sixth item
"""

ISSUES = """# Issues

Only the Product Owner adds rows; agents never infer numbers.

| ID | Issue | Note |
|----|-------|------|
| F01 | #33 | tracking |
| A01 | #1 | |
| A02 | #3 | |
| A03 | #2 | |
| A04 | #4 | |
| A06 | #6 | |
"""

EVIDENCE = """# Evidence F01-A02

## Permitted paths
- `src/a02/*`
- `docs/a02/`

## Notes
- `not/a/glob/*`
"""

GIT_ID = ["-c", "user.name=t", "-c", "user.email=t@example.invalid"]


def ev(*globs):
    """Evidence text whose Permitted paths section lists the given globs."""
    return "# E\n\n## Permitted paths\n" + "".join(
        "- `%s`\n" % g for g in globs) + "\n## Notes\n"


def state_text(accepted="F01/A01"):
    return "# State\n\nAccepted slices: %s\n" % accepted


def git(cwd, *args):
    return subprocess.run(["git"] + list(args), cwd=cwd, check=True,
                          capture_output=True, text=True).stdout.strip()


def write(root, rel, text):
    path = os.path.join(root, rel)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w") as fh:
        fh.write(text)


class Result:
    def __init__(self, proc):
        self.code = proc.returncode
        self.out = proc.stdout
        self.err = proc.stderr
        lines = proc.stdout.splitlines()
        self.first = lines[0] if lines else ""
        self.data = None
        if len(lines) > 1:
            try:
                self.data = json.loads(lines[1])
            except ValueError:
                self.data = None


class ScopeTestCase(unittest.TestCase):
    def setUp(self):
        self.dirs = []

    def tearDown(self):
        for d in self.dirs:
            shutil.rmtree(d, ignore_errors=True)

    def make_repo(self, accepted="F01/A01", branch="feat/f01-a02-x",
                  backlog=BACKLOG, issues=ISSUES, state=None,
                  evidence=EVIDENCE, evidence_name="F01-A02.md", extra=None):
        root = tempfile.mkdtemp(prefix="sdscope-")
        self.dirs.append(root)
        git(root, "init", "-q")
        git(root, "checkout", "-q", "-b", "main")
        write(root, "docs/backlog.md", backlog)
        if issues is not None:
            write(root, "docs/issues.md", issues)
        write(root, "docs/state.md",
              state if state is not None else state_text(accepted))
        if evidence is not None:
            write(root, "docs/evidence/" + evidence_name, evidence)
        write(root, "src/a02/keep.txt", "keep\n")
        for rel, text in (extra or {}).items():
            write(root, rel, text)
        git(root, "add", "-A")
        git(root, *GIT_ID, "commit", "-q", "-m", "base")
        self.base = git(root, "rev-parse", "HEAD")
        if branch == "DETACHED":
            git(root, "checkout", "-q", "--detach")
        elif branch != "main":
            git(root, "checkout", "-q", "-b", branch)
        return root

    def run_script(self, root, *args):
        proc = subprocess.run([sys.executable, SCRIPT] + list(args),
                              cwd=root, capture_output=True, text=True,
                              timeout=60)
        return Result(proc)

    def assert_reject(self, res, *phrases):
        self.assertEqual(res.code, 2, res.err + res.out)
        self.assertTrue(res.err.startswith("REJECT") or "\nREJECT" in res.err,
                        res.err)
        self.assertNotEqual(res.first, "PASS")
        for p in phrases:
            self.assertIn(p, res.err)

    def assert_pass(self, res):
        self.assertEqual(res.code, 0, res.err + res.out)
        self.assertEqual(res.first, "PASS")
        self.assertIsNotNone(res.data, res.out)


class PositiveTests(ScopeTestCase):
    def test_build_pass(self):
        for cmd in ("build", "review", "close"):
            with self.subTest(command=cmd):
                root = self.make_repo()
                res = self.run_script(root, cmd, "F01", "A02")
                self.assert_pass(res)
                d = res.data
                self.assertEqual(d["command"], cmd)
                self.assertEqual(d["milestone"], "F01")
                self.assertEqual(d["item"], "A02")
                self.assertEqual(d["issue"], 3)
                self.assertEqual(d["tracking_issue"], 33)
                self.assertEqual(d["predecessor"], "F01/A01")
                self.assertEqual(d["evidence"], "docs/evidence/F01-A02.md")
                self.assertIs(d["evidence_exists"], True)
                self.assertEqual(d["branch"], "feat/f01-a02-x")

    def test_first_item_has_no_predecessor(self):
        root = self.make_repo(accepted="none", branch="feat/f01-a01-x",
                              evidence=None)
        res = self.run_script(root, "build", "F01", "A01")
        self.assert_pass(res)
        self.assertIsNone(res.data["predecessor"])
        self.assertEqual(res.data["issue"], 1)
        self.assertEqual(res.data["evidence"], "docs/evidence/F01-A01.md")
        self.assertIs(res.data["evidence_exists"], False)

    def test_tracking_issue_null_when_milestone_row_absent(self):
        issues = ISSUES.replace("| F01 | #33 | tracking |\n", "")
        root = self.make_repo(issues=issues)
        res = self.run_script(root, "build", "F01", "A02")
        self.assert_pass(res)
        self.assertIsNone(res.data["tracking_issue"])

    def test_check_diff_pass(self):
        root = self.make_repo()
        write(root, "src/a02/new.py", "x = 1\n")          # untracked, allowed
        write(root, "src/a02/keep.txt", "changed\n")       # unstaged
        write(root, "docs/evidence/F01-A02.md", EVIDENCE + "\nmore\n")
        write(root, "docs/state.md", state_text() + "extra\n")
        res = self.run_script(root, "check-diff", "F01", "A02",
                              "--base", self.base)
        self.assert_pass(res)
        d = res.data
        self.assertEqual(d["command"], "check-diff")
        self.assertEqual(d["milestone"], "F01")
        self.assertEqual(d["item"], "A02")
        self.assertEqual(d["files_checked"], 4)
        self.assertEqual(d["base"], self.base)
        self.assertEqual(d["base"], git(root, "merge-base", "HEAD", "main"))
        self.assertEqual(d["globs"], ["src/a02/*", "docs/a02/"])

    def test_check_diff_directory_glob_and_committed_change(self):
        root = self.make_repo()
        write(root, "docs/a02/page.md", "p\n")
        git(root, "add", "-A")
        git(root, *GIT_ID, "commit", "-q", "-m", "work")
        res = self.run_script(root, "check-diff", "F01", "A02",
                              "--base", self.base)
        self.assert_pass(res)
        self.assertEqual(res.data["base"], self.base)
        self.assertEqual(res.data["globs"], ["src/a02/*", "docs/a02/"])


class ArgumentRejectTests(ScopeTestCase):
    def setUp(self):
        super().setUp()
        self.root = self.make_repo()

    def rej(self, *args):
        res = self.run_script(self.root, *args)
        self.assert_reject(res)
        return res

    def test_no_args(self):
        self.rej()

    def test_one_token(self):
        self.rej("build", "F01")

    def test_command_only_three_tokens_extra(self):
        self.rej("build", "F01", "A02", "A03")

    def test_extra_token(self):
        self.rej("build", "F01", "A02", "extra")

    def test_lowercase(self):
        self.rej("build", "f01", "a02")

    def test_short_numbers(self):
        self.rej("build", "F1", "A2")

    def test_injection_is_not_echoed(self):
        res = self.rej("build", "F01", "A02;rm")
        self.assertNotIn("rm", res.err.replace("REJECT", ""))
        self.assertIn("<invalid>", res.err)
        res = self.rej("build", "F01", "A02 $(touch pwned)")
        self.assertNotIn("pwned", res.err)
        self.assertFalse(os.path.exists(os.path.join(self.root, "pwned")))

    def test_unknown_command(self):
        self.rej("deploy", "F01", "A02")

    def test_unknown_option(self):
        self.rej("--root", "/tmp", "build", "F01", "A02")

    def test_check_diff_without_base(self):
        self.rej("check-diff", "F01", "A02")

    def test_check_diff_wrong_flag(self):
        self.rej("check-diff", "F01", "A02", "--against", self.base)

    def test_check_diff_extra_token(self):
        self.rej("check-diff", "F01", "A02", "--base", self.base, "x")

    def test_build_with_base_flag(self):
        self.rej("build", "F01", "A02", "--base", self.base)

    def test_bad_base_rev_unresolvable(self):
        self.rej("check-diff", "F01", "A02", "--base", "deadbeef")

    def test_bad_base_rev_option_like(self):
        res = self.rej("check-diff", "F01", "A02", "--base", "--output=x")
        self.assertFalse(os.path.exists(os.path.join(self.root, "x")))
        self.assertNotIn("--output=x", res.err)

    def test_bad_base_rev_characters(self):
        self.rej("check-diff", "F01", "A02", "--base", "HEAD;ls")


class ScopeRejectTests(ScopeTestCase):
    def test_unknown_milestone(self):
        root = self.make_repo(branch="feat/f09-a02-x")
        res = self.run_script(root, "build", "F09", "A02")
        self.assert_reject(res, "unknown milestone")

    def test_item_not_in_backlog(self):
        root = self.make_repo(branch="feat/f01-a07-x")
        res = self.run_script(root, "build", "F01", "A07")
        self.assert_reject(res, "item not in milestone")

    def test_item_not_in_milestone(self):
        root = self.make_repo(branch="feat/f02-a02-x")
        res = self.run_script(root, "build", "F02", "A02")
        self.assert_reject(res, "item not in milestone")

    def test_item_without_issue_row(self):
        root = self.make_repo(accepted="F01/A01 F01/A02 F01/A03 F01/A04",
                              branch="feat/f01-a05-x")
        res = self.run_script(root, "build", "F01", "A05")
        self.assert_reject(res, "issue number not recorded")

    def test_duplicate_issue_rows(self):
        root = self.make_repo(issues=ISSUES + "| A02 | #9 | |\n")
        self.assert_reject(self.run_script(root, "build", "F01", "A02"))

    def test_issues_file_missing(self):
        root = self.make_repo(issues=None)
        self.assert_reject(self.run_script(root, "build", "F01", "A02"))

    def test_predecessor_not_accepted(self):
        root = self.make_repo(accepted="none")
        res = self.run_script(root, "build", "F01", "A02")
        self.assert_reject(res, "predecessor F01/A01 not accepted")

    def test_predecessor_across_milestones(self):
        root = self.make_repo(accepted="F01/A01 F01/A02 F01/A03",
                              branch="feat/f02-a06-x")
        res = self.run_script(root, "build", "F02", "A06")
        self.assert_reject(res, "predecessor F01/A05 not accepted")

    def test_predecessor_across_milestones_accepted_passes(self):
        root = self.make_repo(
            accepted="F01/A01 F01/A02 F01/A03 F01/A04 F01/A05",
            branch="feat/f02-a06-x")
        res = self.run_script(root, "build", "F02", "A06")
        self.assert_pass(res)
        self.assertEqual(res.data["predecessor"], "F01/A05")
        self.assertEqual(res.data["issue"], 6)

    def test_working_tree_state_forgery_ignored(self):
        root = self.make_repo(accepted="none")
        write(root, "docs/state.md", state_text("F01/A01"))
        res = self.run_script(root, "build", "F01", "A02")
        self.assert_reject(res, "predecessor F01/A01 not accepted")

    def test_committed_state_forgery_on_branch_ignored(self):
        root = self.make_repo(accepted="none")
        write(root, "docs/state.md", state_text("F01/A01"))
        git(root, "add", "-A")
        git(root, *GIT_ID, "commit", "-q", "-m", "forge")
        res = self.run_script(root, "build", "F01", "A02")
        self.assert_reject(res, "predecessor F01/A01 not accepted")

    def test_committed_issue_row_forgery_on_branch_ignored(self):
        root = self.make_repo(accepted="F01/A01 F01/A02 F01/A03 F01/A04",
                              branch="feat/f01-a05-x")
        write(root, "docs/issues.md", ISSUES + "| A05 | #5 | |\n")
        git(root, "add", "-A")
        git(root, *GIT_ID, "commit", "-q", "-m", "forge")
        res = self.run_script(root, "build", "F01", "A05")
        self.assert_reject(res, "issue number not recorded")

    def test_committed_backlog_forgery_on_branch_ignored(self):
        root = self.make_repo()
        write(root, "docs/backlog.md",
              BACKLOG.replace("- A01 | first item\n", ""))
        git(root, "add", "-A")
        git(root, *GIT_ID, "commit", "-q", "-m", "forge")
        res = self.run_script(root, "build", "F01", "A02")
        self.assert_pass(res)
        self.assertEqual(res.data["predecessor"], "F01/A01")

    def test_working_tree_issue_row_ignored(self):
        root = self.make_repo(accepted="F01/A01 F01/A02 F01/A03 F01/A04",
                              branch="feat/f01-a05-x")
        write(root, "docs/issues.md", ISSUES + "| A05 | #5 | |\n")
        res = self.run_script(root, "build", "F01", "A05")
        self.assert_reject(res, "issue number not recorded")

    def test_working_tree_backlog_edit_ignored(self):
        root = self.make_repo()
        write(root, "docs/backlog.md",
              BACKLOG.replace("- A02 | second item\n", ""))
        res = self.run_script(root, "build", "F01", "A02")
        self.assert_pass(res)

    def test_already_accepted(self):
        root = self.make_repo(accepted="F01/A01 F01/A02")
        for cmd in ("build", "review", "close"):
            with self.subTest(command=cmd):
                res = self.run_script(root, cmd, "F01", "A02")
                self.assert_reject(res, "already accepted")

    def test_branch_main(self):
        root = self.make_repo(branch="main")
        self.assert_reject(self.run_script(root, "build", "F01", "A02"))

    def test_branch_master(self):
        root = self.make_repo(branch="master")
        self.assert_reject(self.run_script(root, "build", "F01", "A02"))

    def test_detached_head(self):
        root = self.make_repo(branch="DETACHED")
        self.assert_reject(self.run_script(root, "build", "F01", "A02"))

    def test_branch_for_other_item(self):
        root = self.make_repo(branch="feat/f01-a03-x")
        res = self.run_script(root, "build", "F01", "A02")
        self.assert_reject(res)
        self.assertIn("feat/f01-a02-", res.err)

    def test_branch_without_item(self):
        root = self.make_repo(branch="feat/something")
        self.assert_reject(self.run_script(root, "build", "F01", "A02"))

    def test_branch_with_two_items(self):
        root = self.make_repo(branch="feat/f01-a02-a03-x")
        self.assert_reject(self.run_script(root, "build", "F01", "A02"))

    def test_branch_with_other_milestone(self):
        root = self.make_repo(branch="feat/f02-f01-a02-x")
        self.assert_reject(self.run_script(root, "build", "F01", "A02"))

    def test_branch_token_not_standalone(self):
        root = self.make_repo(branch="feat/xa02-y")
        self.assert_reject(self.run_script(root, "build", "F01", "A02"))

    def test_state_missing_accepted_line(self):
        root = self.make_repo(state="# State\n\nnothing here\n")
        self.assert_reject(self.run_script(root, "build", "F01", "A02"))

    def test_state_duplicate_accepted_line(self):
        root = self.make_repo(
            state=state_text() + "Accepted slices: none\n")
        self.assert_reject(self.run_script(root, "build", "F01", "A02"))

    def test_check_diff_applies_scope_checks(self):
        root = self.make_repo(accepted="none")
        res = self.run_script(root, "check-diff", "F01", "A02",
                              "--base", self.base)
        self.assert_reject(res, "predecessor F01/A01 not accepted")


class CheckDiffRejectTests(ScopeTestCase):
    def check(self, root):
        return self.run_script(root, "check-diff", "F01", "A02",
                              "--base", self.base)

    def test_evidence_missing(self):
        root = self.make_repo(evidence=None)
        self.assert_reject(self.check(root))

    def test_no_permitted_paths_section(self):
        root = self.make_repo(evidence="# Evidence\n\n- `src/a02/*`\n")
        self.assert_reject(self.check(root))

    def test_permitted_paths_zero_globs(self):
        root = self.make_repo(
            evidence="# E\n\n## Permitted paths\nnone yet\n\n## Other\n"
                     "- `src/a02/*`\n")
        self.assert_reject(self.check(root))

    def test_out_of_scope_file(self):
        root = self.make_repo()
        write(root, "src/a02/ok.py", "1\n")
        write(root, "src/other/bad.py", "1\n")
        git(root, "add", "src/other/bad.py")
        res = self.check(root)
        self.assert_reject(res, "OUT-OF-SCOPE src/other/bad.py",
                           "1 file(s) outside A02 scope")
        self.assertNotIn("src/a02/ok.py", res.err)

    def test_modified_tracked_out_of_scope(self):
        root = self.make_repo()
        write(root, "docs/backlog.md", BACKLOG + "\n")
        res = self.check(root)
        self.assert_reject(res, "PROTECTED docs/backlog.md")

    def test_untracked_out_of_scope_detected(self):
        root = self.make_repo()
        write(root, "stray/new.txt", "x\n")
        res = self.check(root)
        self.assert_reject(res, "OUT-OF-SCOPE stray/new.txt")

    def test_committed_out_of_scope_detected(self):
        root = self.make_repo()
        write(root, "stray/c.txt", "x\n")
        git(root, "add", "-A")
        git(root, *GIT_ID, "commit", "-q", "-m", "stray")
        res = self.check(root)
        self.assert_reject(res, "OUT-OF-SCOPE stray/c.txt")

    def test_count_in_summary(self):
        root = self.make_repo()
        write(root, "stray/a.txt", "x\n")
        write(root, "stray/b.txt", "x\n")
        res = self.check(root)
        self.assert_reject(res, "2 file(s) outside A02 scope")

    def test_protected_paths_denied_even_if_glob_matches(self):
        protected = [
            ".claude/x",
            ".claude/skills/sd-build/SKILL.md",
            "CLAUDE.md",
            "src/CLAUDE.md",
            "FIRST-SESSION.md",
            "scripts/check_kit.py",
            "scripts/sd_scope.py",
            "scripts/tests/test_x.py",
            "docs/issues.md",
            "docs/decisions/x.md",
            "docs/security.md",
            "docs/backlog.md",
            "docs/roadmap.md",
            "docs/product.md",
            "docs/operations.md",
            ".github/CODEOWNERS",
            "docs/evidence/F01-A03.md",
        ]
        for rel in protected:
            with self.subTest(path=rel):
                globs = [rel]
                if "/" in rel:
                    globs.append(rel.split("/")[0] + "/*")
                root = self.make_repo(evidence=ev(*globs))
                write(root, rel, "x\n")
                res = self.check(root)
                self.assert_reject(res, "PROTECTED " + rel)

    def test_protected_modified_tracked_file(self):
        root = self.make_repo(evidence=ev("docs/*"))
        write(root, "docs/issues.md", ISSUES + "| A09 | #9 | |\n")
        res = self.check(root)
        self.assert_reject(res, "PROTECTED docs/issues.md")

    # R1 rename handling
    def test_committed_rename_of_protected_file_denied(self):
        root = self.make_repo(evidence=ev("src/a02/*"),
                              extra={"CLAUDE.md": "rules\n"})
        git(root, "mv", "CLAUDE.md", "src/a02/x")
        git(root, *GIT_ID, "commit", "-q", "-m", "rename")
        res = self.check(root)
        self.assert_reject(res, "PROTECTED CLAUDE.md")

    def test_staged_rename_of_protected_file_denied(self):
        root = self.make_repo(
            evidence=ev("src/a02/*"),
            extra={".claude/skills/x.md": "skill\n"})
        git(root, "mv", ".claude/skills/x.md", "src/a02/x.md")
        res = self.check(root)
        self.assert_reject(res, "PROTECTED .claude/skills/x.md")

    # R2 trusted base
    def test_base_head_rejected_after_committing_out_of_scope(self):
        root = self.make_repo()
        write(root, "stray/c.txt", "x\n")
        git(root, "add", "-A")
        git(root, *GIT_ID, "commit", "-q", "-m", "stray")
        res = self.run_script(root, "check-diff", "F01", "A02",
                              "--base", "HEAD")
        self.assert_reject(res, "base must be the merge-base with main")
        res = self.check(root)
        self.assert_reject(res, "OUT-OF-SCOPE stray/c.txt")

    def test_base_other_commit_rejected(self):
        root = self.make_repo()
        write(root, "src/a02/n.py", "1\n")
        git(root, "add", "-A")
        git(root, *GIT_ID, "commit", "-q", "-m", "w")
        early = git(root, "rev-parse", "HEAD")
        res = self.run_script(root, "check-diff", "F01", "A02",
                              "--base", early)
        self.assert_reject(res, "base must be the merge-base with main")

    def test_main_branch_missing_rejected(self):
        root = self.make_repo()
        git(root, "branch", "-m", "main", "trunk")
        res = self.check(root)
        self.assert_reject(res, "main branch not found")

    # R4 glob hygiene
    def test_hostile_globs_rejected(self):
        bad = ["*", "s*/a02/x", "?rc/x", "[s]rc/x", "src/**", "**/x",
               "src/a**/x", "path/glob", ""]
        for g in bad:
            with self.subTest(glob=g):
                root = self.make_repo(evidence=ev("src/a02/*", g))
                self.assert_reject(self.check(root))

    # R5 guarded paths
    def test_guarded_path_via_wildcard_denied(self):
        for rel in (".github/workflows/ci.yml", "templates/evidence.md"):
            with self.subTest(path=rel):
                top = rel.split("/")[0]
                root = self.make_repo(evidence=ev(top + "/*"))
                write(root, rel, "x\n")
                self.assert_reject(self.check(root), "GUARDED " + rel)

    def test_guarded_path_unlisted_denied(self):
        root = self.make_repo(evidence=ev("src/a02/*"))
        write(root, ".gitignore", "x\n")
        write(root, ".gitattributes", "x\n")
        res = self.check(root)
        self.assert_reject(res, "GUARDED .gitignore", "GUARDED .gitattributes")

    def test_guarded_path_exact_literal_allowed(self):
        root = self.make_repo(
            evidence=ev("src/a02/*", ".github/workflows/ci.yml"))
        write(root, ".github/workflows/ci.yml", "x\n")
        res = self.check(root)
        self.assert_pass(res)
        self.assertIn(".github/workflows/ci.yml", res.data["globs"])

    def test_ignored_claude_file_protected(self):
        root = self.make_repo(
            evidence=ev("src/a02/*"),
            extra={".gitignore": ".claude/settings.local.json\n"})
        write(root, ".claude/settings.local.json", "{}\n")
        status = git(root, "status", "--porcelain")
        self.assertNotIn("settings.local.json", status)
        res = self.check(root)
        self.assert_reject(res, "PROTECTED .claude/settings.local.json")

    # N1 nested .claude and CLAUDE.local.md
    def test_nested_claude_dir_protected(self):
        rel = "src/a02/.claude/skills/x/SKILL.md"
        root = self.make_repo(evidence=ev("src/a02/*"))
        write(root, rel, "x\n")
        self.assert_reject(self.check(root), "PROTECTED " + rel)

    def test_claude_local_md_protected(self):
        rel = "src/a02/CLAUDE.local.md"
        root = self.make_repo(evidence=ev("src/a02/*"))
        write(root, rel, "x\n")
        self.assert_reject(self.check(root), "PROTECTED " + rel)

    IGNORE_NESTED = "**/.claude/settings.local.json\nCLAUDE.local.md\n"

    def _ignored_protected(self, rel):
        root = self.make_repo(evidence=ev("src/a02/*"),
                              extra={".gitignore": self.IGNORE_NESTED})
        write(root, rel, "{}\n")
        proc = subprocess.run(["git", "check-ignore", rel], cwd=root,
                              capture_output=True, text=True)
        self.assertEqual(proc.returncode, 0, "fixture file is not ignored")
        self.assertEqual(proc.stdout.strip(), rel)
        self.assert_reject(self.check(root), "PROTECTED " + rel)

    def test_ignored_nested_claude_file_protected(self):
        self._ignored_protected("src/a02/.claude/settings.local.json")

    def test_ignored_claude_local_md_protected(self):
        self._ignored_protected("src/a02/CLAUDE.local.md")

    # R6 git invocations disable fsmonitor
    def test_every_git_call_disables_fsmonitor(self):
        real = shutil.which("git")
        self.assertTrue(real)
        bindir = tempfile.mkdtemp(prefix="sdscope-bin-")
        self.dirs.append(bindir)
        log = os.path.join(bindir, "calls.log")
        wrapper = os.path.join(bindir, "git")
        with open(wrapper, "w") as fh:
            fh.write("#!/bin/sh\nprintf '%%s\\n' \"$*\" >> '%s'\n"
                     "exec '%s' \"$@\"\n" % (log, real))
        os.chmod(wrapper, 0o755)
        root = self.make_repo()
        write(root, "src/a02/new.py", "1\n")
        env = dict(os.environ, PATH=bindir + os.pathsep + os.environ["PATH"])
        proc = subprocess.run(
            [sys.executable, SCRIPT, "check-diff", "F01", "A02",
             "--base", self.base],
            cwd=root, capture_output=True, text=True, env=env, timeout=60)
        self.assertEqual(proc.returncode, 0, proc.stderr)
        with open(log) as fh:
            calls = [c for c in fh.read().splitlines() if c]
        self.assertTrue(calls)
        for c in calls:
            self.assertTrue(c.startswith("-c core.fsmonitor=false "), c)

    def test_accepted_line_change_in_working_tree_denied(self):
        root = self.make_repo()
        write(root, "docs/state.md", state_text("F01/A01 F01/A02"))
        res = self.check(root)
        self.assert_reject(
            res, "PROTECTED docs/state.md (Accepted slices line)")

    def test_accepted_line_change_committed_denied(self):
        root = self.make_repo()
        write(root, "docs/state.md", state_text("F01/A01 F01/A02"))
        git(root, "add", "-A")
        git(root, *GIT_ID, "commit", "-q", "-m", "accept")
        res = self.check(root)
        self.assert_reject(
            res, "PROTECTED docs/state.md (Accepted slices line)")

    def test_own_evidence_and_state_allowed_without_glob(self):
        root = self.make_repo()
        write(root, "docs/evidence/F01-A02.md", EVIDENCE + "\nappend\n")
        write(root, "docs/state.md", state_text() + "x\n")
        self.assert_pass(self.check(root))


class StagedOnlyTests(ScopeTestCase):
    """TOOL-002: changes that exist only in the index must be detected."""

    def setUp(self):
        super().setUp()
        self.orig = "rules\n"

    def repo(self, extra=None):
        files = {"CLAUDE.md": self.orig, "README.md": "readme\n"}
        files.update(extra or {})
        return self.make_repo(evidence=ev("src/a02/*"), extra=files)

    def check(self, root):
        return self.run_script(root, "check-diff", "F01", "A02",
                               "--base", self.base)

    def staged(self, root):
        return git(root, "diff", "--cached", "--name-only",
                   "--no-renames").splitlines()

    def test_staged_protected_modification_restored_worktree(self):
        root = self.repo()
        write(root, "CLAUDE.md", "tampered\n")
        git(root, "add", "CLAUDE.md")
        write(root, "CLAUDE.md", self.orig)
        self.assertEqual(self.staged(root), ["CLAUDE.md"])
        # worktree matches base, so a worktree-vs-base diff is empty
        self.assertEqual(git(root, "diff", "--name-only", self.base), "")
        self.assertEqual(git(root, "diff", "--name-only"), "CLAUDE.md")
        self.assert_reject(self.check(root), "PROTECTED CLAUDE.md")

    def test_staged_protected_deletion_restored_worktree(self):
        root = self.repo()
        git(root, "rm", "-q", "--cached", "CLAUDE.md")
        write(root, "CLAUDE.md", self.orig)
        self.assertEqual(self.staged(root), ["CLAUDE.md"])
        self.assertTrue(os.path.exists(os.path.join(root, "CLAUDE.md")))
        self.assert_reject(self.check(root), "PROTECTED CLAUDE.md")

    def test_staged_protected_rename(self):
        root = self.repo()
        git(root, "mv", "CLAUDE.md", "src/a02/notes.md")
        os.remove(os.path.join(root, "src/a02/notes.md"))
        write(root, "CLAUDE.md", self.orig)
        self.assertIn("CLAUDE.md", self.staged(root))
        self.assertIn("src/a02/notes.md", self.staged(root))
        self.assertFalse(
            os.path.exists(os.path.join(root, "src/a02/notes.md")))
        self.assert_reject(self.check(root), "PROTECTED CLAUDE.md")

    def test_staged_out_of_scope_modification_restored_worktree(self):
        root = self.repo()
        write(root, "README.md", "changed\n")
        git(root, "add", "README.md")
        write(root, "README.md", "readme\n")
        self.assertEqual(self.staged(root), ["README.md"])
        self.assertEqual(git(root, "status", "--porcelain"), "MM README.md")
        self.assert_reject(self.check(root), "OUT-OF-SCOPE README.md")

    def test_staged_in_scope_change_passes(self):
        root = self.repo()
        write(root, "src/a02/app.txt", "app\n")
        git(root, "add", "src/a02/app.txt")
        self.assertEqual(self.staged(root), ["src/a02/app.txt"])
        self.assert_pass(self.check(root))

    def test_staged_in_scope_change_restored_worktree_passes(self):
        root = self.repo()
        write(root, "src/a02/app.txt", "app\n")
        git(root, "add", "src/a02/app.txt")
        os.remove(os.path.join(root, "src/a02/app.txt"))
        self.assertEqual(self.staged(root), ["src/a02/app.txt"])
        self.assertFalse(os.path.exists(os.path.join(root, "src/a02/app.txt")))
        self.assert_pass(self.check(root))


class ToolTwoRoundTwoTests(ScopeTestCase):
    """TOOL-002 round 2 (security-lead F1 to F5) reproductions."""

    def repo(self, extra=None, evidence=None):
        files = {"CLAUDE.md": "rules\n", "FIRST-SESSION.md": "first\n"}
        files.update(extra or {})
        return self.make_repo(evidence=evidence or ev("src/a02/*"),
                              extra=files)

    def check(self, root, env=None, base=None):
        proc = subprocess.run(
            [sys.executable, SCRIPT, "check-diff", "F01", "A02",
             "--base", base or self.base],
            cwd=root, capture_output=True, text=True, env=env, timeout=60)
        return Result(proc)

    def exclude(self, root, *lines):
        with open(os.path.join(root, ".git", "info", "exclude"), "a") as fh:
            fh.write("".join(l + "\n" for l in lines))

    def assert_ignored(self, root, rel):
        proc = subprocess.run(["git", "check-ignore", "-q", rel], cwd=root)
        self.assertEqual(proc.returncode, 0, rel + " is not ignored")

    # F1
    def test_staged_accepted_slices_line_restored_worktree(self):
        root = self.repo()
        write(root, "docs/state.md", state_text("F01/A01 F01/A02"))
        git(root, "add", "docs/state.md")
        write(root, "docs/state.md", state_text("F01/A01"))
        self.assertIn("MM docs/state.md", git(root, "status", "--porcelain"))
        self.assert_reject(
            self.check(root),
            "PROTECTED docs/state.md (Accepted slices line)")

    def test_staged_state_deletion_fails_closed(self):
        root = self.repo()
        git(root, "rm", "-q", "--cached", "docs/state.md")
        self.assertTrue(os.path.exists(os.path.join(root, "docs/state.md")))
        self.assertIn("D  docs/state.md", git(root, "status", "--porcelain"))
        self.assert_reject(self.check(root))

    # F2
    def test_ignored_nested_claude_md_protected(self):
        root = self.repo()
        rel = "src/a02/CLAUDE.md"
        self.exclude(root, rel)
        write(root, rel, "x\n")
        self.assert_ignored(root, rel)
        self.assert_reject(self.check(root), "PROTECTED " + rel)

    def test_ignored_nested_claude_md_via_nested_gitignore(self):
        root = self.repo()
        rel = "src/a02/CLAUDE.md"
        write(root, "src/a02/.gitignore", "CLAUDE.md\n")
        git(root, "add", "-A")
        git(root, *GIT_ID, "commit", "-q", "-m", "ignore")
        write(root, rel, "x\n")
        self.assert_ignored(root, rel)
        self.assert_reject(self.check(root), "PROTECTED " + rel)

    def test_ignored_test_module_protected(self):
        root = self.repo()
        rel = "scripts/tests/test_zz.py"
        self.exclude(root, rel)
        write(root, rel, "x\n")
        self.assert_ignored(root, rel)
        self.assert_reject(self.check(root), "PROTECTED " + rel)

    def test_ignored_protected_file_literal(self):
        # FIRST-SESSION.md is absent at base here, then created and ignored
        root = self.make_repo(evidence=ev("src/a02/*"))
        rel = "FIRST-SESSION.md"
        self.assertEqual(git(root, "ls-files", rel), "")
        self.exclude(root, rel)
        write(root, rel, "x\n")
        self.assert_ignored(root, rel)
        self.assert_reject(self.check(root), "PROTECTED " + rel)

    # F3
    def _nested_repo(self, root, commit):
        nested = os.path.join(root, "src/a02/tool")
        os.makedirs(nested)
        git(nested, "init", "-q")
        write(nested, "CLAUDE.md", "x\n")
        if commit:
            git(nested, "add", "-A")
            git(nested, *GIT_ID, "commit", "-q", "-m", "n")
        self.assertTrue(os.path.isdir(os.path.join(nested, ".git")))

    def test_untracked_nested_repo_rejected(self):
        root = self.repo()
        self._nested_repo(root, commit=False)
        res = self.check(root)
        self.assert_reject(res, "src/a02/tool")

    def test_staged_gitlink_rejected_even_with_ignore_submodules(self):
        root = self.repo()
        self._nested_repo(root, commit=True)
        git(root, "add", "src/a02/tool")
        self.assertTrue(git(root, "ls-files", "-s", "src/a02/tool")
                        .startswith("160000"))
        git(root, "config", "diff.ignoreSubmodules", "all")
        res = self.check(root)
        self.assert_reject(res, "GITLINK src/a02/tool")

    # F4
    def _wrapper(self):
        real = shutil.which("git")
        bindir = tempfile.mkdtemp(prefix="sdscope-bin-")
        self.dirs.append(bindir)
        log = os.path.join(bindir, "calls.log")
        wrapper = os.path.join(bindir, "git")
        with open(wrapper, "w") as fh:
            fh.write("#!/bin/sh\nprintf '%%s\\n' \"$*\" >> '%s'\n"
                     "exec '%s' \"$@\"\n" % (log, real))
        os.chmod(wrapper, 0o755)
        return bindir, log

    def test_staged_diff_against_trusted_base_is_called(self):
        bindir, log = self._wrapper()
        root = self.repo()
        write(root, "src/a02/new.py", "1\n")
        env = dict(os.environ, PATH=bindir + os.pathsep + os.environ["PATH"])
        res = self.check(root, env=env)
        self.assert_pass(res)
        with open(log) as fh:
            calls = fh.read().splitlines()
        wanted = "diff --cached --no-renames --name-only -z %s --" % self.base
        self.assertTrue(any(wanted in c for c in calls), calls)

    # F5
    def test_git_index_file_env_ignored(self):
        root = self.repo()
        write(root, "CLAUDE.md", "tampered\n")
        git(root, "add", "CLAUDE.md")
        write(root, "CLAUDE.md", "rules\n")
        self.assertEqual(git(root, "diff", "--cached", "--name-only"),
                         "CLAUDE.md")
        alt = os.path.join(tempfile.mkdtemp(prefix="sdscope-idx-"), "index")
        self.dirs.append(os.path.dirname(alt))
        subprocess.run(["git", "read-tree", "HEAD"], cwd=root, check=True,
                       env=dict(os.environ, GIT_INDEX_FILE=alt))
        self.assertTrue(os.path.exists(alt))
        env = dict(os.environ, GIT_INDEX_FILE=alt)
        self.assert_reject(self.check(root, env=env), "PROTECTED CLAUDE.md")

    def test_main_tag_does_not_steer_base(self):
        root = self.repo()
        write(root, "CLAUDE.md", "tampered\n")
        git(root, "add", "-A")
        git(root, *GIT_ID, "commit", "-q", "-m", "protected change")
        write(root, "src/a02/ok.py", "1\n")
        git(root, "add", "-A")
        git(root, *GIT_ID, "commit", "-q", "-m", "benign")
        git(root, "tag", "main", "HEAD")
        head = git(root, "rev-parse", "HEAD")
        # precondition: the tag shadows the branch in plain rev resolution
        shadow = subprocess.run(["git", "rev-parse", "main"], cwd=root,
                                capture_output=True, text=True).stdout.strip()
        self.assertEqual(shadow, head, "tag did not shadow branch")
        self.assertEqual(git(root, "rev-parse", "refs/heads/main"), self.base)
        for base in (head, self.base):
            with self.subTest(base=base[:7]):
                res = self.check(root, base=base)
                self.assertNotEqual(res.first, "PASS", res.out + res.err)
                self.assertEqual(res.code, 2, res.out + res.err)


class ImportTests(unittest.TestCase):
    def test_only_stdlib_imports(self):
        self.assertTrue(os.path.isfile(SCRIPT), "scripts/sd_scope.py missing")
        with open(SCRIPT) as fh:
            tree = ast.parse(fh.read())
        stdlib = getattr(sys, "stdlib_module_names", None)
        if stdlib is None:  # Python < 3.10
            stdlib = {"argparse", "fnmatch", "json", "os", "re", "subprocess",
                      "sys", "pathlib", "typing", "__future__", "shlex",
                      "collections", "functools", "itertools"}
        names = set()
        for node in ast.walk(tree):
            if isinstance(node, ast.Import):
                names.update(a.name.split(".")[0] for a in node.names)
            elif isinstance(node, ast.ImportFrom):
                self.assertEqual(node.level, 0, "relative import")
                names.add((node.module or "").split(".")[0])
        self.assertTrue(names <= set(stdlib), sorted(names - set(stdlib)))


if __name__ == "__main__":
    unittest.main()
