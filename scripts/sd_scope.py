"""Issue-scope gate for /sd-build, /sd-review and /sd-close (TOOL-001).

Usage:
  python3 scripts/sd_scope.py build|review|close <milestone> <item>
  python3 scripts/sd_scope.py check-diff <milestone> <item> --base <rev>

Read-only, offline, standard library only. Prints PASS and one JSON line on
success (exit 0) or one REJECT line on stderr (exit 2). It has no options,
overrides or environment switches, and never echoes unvalidated input.
"""
import fnmatch
import json
import os
import re
import subprocess
import sys

PROTECTED_FILES = {"FIRST-SESSION.md", "scripts/check_kit.py",
                   "scripts/sd_scope.py", "docs/issues.md",
                   "docs/security.md", "docs/backlog.md", "docs/roadmap.md",
                   "docs/product.md", "docs/operations.md",
                   ".github/CODEOWNERS"}
PROTECTED_DIRS = (".claude/", "scripts/tests/", "docs/decisions/")
# Allowed only when listed as an exact literal path, never via a wildcard.
GUARDED_FILES = {".gitignore", ".gitattributes"}
GUARDED_DIRS = (".github/", "templates/")


def reject(reason):
    print("REJECT " + reason, file=sys.stderr)
    sys.exit(2)


def git(root, *args):
    """Run git with an argument list; return (exit code, stdout)."""
    try:
        env = {k: v for k, v in os.environ.items()
               if not k.startswith("GIT_")}
        proc = subprocess.run(
            ["git", "-c", "core.fsmonitor=false", "-c",
             "core.untrackedCache=false", "-c", "diff.ignoreSubmodules=none"]
            + list(args), cwd=root, text=True, errors="replace",
            capture_output=True, env=env)
    except OSError:
        reject("git is not available")
    return proc.returncode, proc.stdout


def committed(root, rel, rev):
    """Read a file as committed at rev, never from the working tree."""
    code, out = git(root, "show", "%s:%s" % (rev, rel))
    if code != 0:
        reject("%s missing at %s" % (rel, "HEAD" if rev == "HEAD" else "base"))
    return out


def accepted_lines(text):
    return re.findall(r"^Accepted slices: .*$", text, re.M)


def worktree_accepted_lines(root):
    try:
        with open(os.path.join(root, "docs/state.md"), encoding="utf-8") as fh:
            return accepted_lines(fh.read())
    except (OSError, UnicodeDecodeError):
        return None


def index_accepted_lines(root):
    code, out = git(root, "show", ":docs/state.md")
    return accepted_lines(out) if code == 0 else None


def gitlinks(root):
    """Paths of every mode-160000 entry in the index and in HEAD."""
    found = set()
    for args in (("ls-files", "-s", "-z"), ("ls-tree", "-r", "-z", "HEAD")):
        code, out = git(root, *args)
        if code != 0:
            reject("git could not list gitlinks")
        for entry in out.split("\0"):
            meta, _, path = entry.partition("\t")
            if path and meta.split(" ", 1)[0] == "160000":
                found.add(path)
    return sorted(found)


def parse_args(argv):
    if len(argv) == 3 and argv[0] in ("build", "review", "close"):
        return argv[0], argv[1], argv[2], None
    if len(argv) == 5 and argv[0] == "check-diff" and argv[3] == "--base":
        return argv[0], argv[1], argv[2], argv[4]
    reject("usage: build|review|close <milestone> <item> or "
           "check-diff <milestone> <item> --base <rev>")


def valid_token(value, pattern, label):
    if not re.fullmatch(pattern, value):
        reject("%s token <invalid>; expected %s" % (label, pattern))


def valid_base(root, rev):
    ok = (re.fullmatch(r"[0-9a-f]{7,40}", rev)
          or (re.fullmatch(r"[A-Za-z0-9._/-]{1,100}", rev)
              and not rev.startswith("-")))
    if not ok:
        reject("base revision <invalid>")
    code, out = git(root, "rev-parse", "--verify", "--quiet",
                    rev + "^{commit}")
    if code != 0 or not out.strip():
        reject("base revision does not resolve to a commit")
    return out.strip()


def trusted_base(root):
    """Merge-base of HEAD and local main: the only trusted base."""
    code, _ = git(root, "rev-parse", "--verify", "--quiet",
                  "refs/heads/main^{commit}")
    if code != 0:
        reject("main branch not found")
    code, out = git(root, "merge-base", "HEAD", "refs/heads/main")
    if code != 0 or not out.strip():
        reject("no merge-base with main")
    return out.strip()


def load_backlog(root, rev):
    """Return ordered [(milestone, item)] from docs/backlog.md."""
    entries, current = [], None
    for line in committed(root, "docs/backlog.md", rev).splitlines():
        head = re.match(r"^## (F\d\d) ", line)
        if head:
            current = head.group(1)
            continue
        item = re.match(r"^- (A\d\d) \| ", line)
        if item and current:
            entries.append((current, item.group(1)))
    return entries


def load_issues(root, rev):
    issues = {}
    for line in committed(root, "docs/issues.md", rev).splitlines():
        row = re.match(r"^\| (F\d\d|A\d\d) \| #(\d+) \|", line)
        if row:
            if row.group(1) in issues:
                reject("duplicate issue row in docs/issues.md")
            issues[row.group(1)] = int(row.group(2))
    return issues


def load_accepted(root, rev):
    lines = re.findall(r"^Accepted slices: (.*)$",
                       committed(root, "docs/state.md", rev), re.M)
    if len(lines) != 1:
        reject("docs/state.md needs exactly one 'Accepted slices:' line")
    if lines[0].strip() == "none":
        return set()
    return set(re.findall(r"F\d\d/A\d\d", lines[0]))


def check_branch(root, milestone, item):
    code, out = git(root, "rev-parse", "--abbrev-ref", "HEAD")
    branch = out.strip()
    hint = "use a branch like feat/%s-%s-<slug>" % (milestone.lower(),
                                                    item.lower())
    if code != 0 or branch in ("HEAD", "main", "master", ""):
        reject("work on a feature branch, not detached HEAD, main or "
               "master; " + hint)
    low = branch.lower()
    standalone = r"(?<![a-z0-9])%s(?![0-9])"
    items = set(re.findall(standalone % r"(a\d\d)", low))
    miles = set(re.findall(standalone % r"(f\d\d)", low))
    if items != {item.lower()} or miles - {milestone.lower()}:
        reject("branch must name only this item; " + hint)
    return branch


def scope(root, command, milestone, item, rev):
    entries = load_backlog(root, rev)
    if milestone not in {m for m, _ in entries}:
        reject("unknown milestone")
    if (milestone, item) not in entries:
        reject("item not in milestone")
    accepted = load_accepted(root, rev)
    index = entries.index((milestone, item))
    pred = None
    if index > 0:
        pred = "%s/%s" % entries[index - 1]
        if pred not in accepted:
            reject("predecessor %s not accepted" % pred)
    if "%s/%s" % (milestone, item) in accepted:
        reject("already accepted")
    issues = load_issues(root, rev)
    if item not in issues:
        reject("issue number not recorded; never inferred")
    branch = check_branch(root, milestone, item)
    evidence = "docs/evidence/%s-%s.md" % (milestone, item)
    return {"command": command, "milestone": milestone, "item": item,
            "issue": issues[item], "tracking_issue": issues.get(milestone),
            "predecessor": pred, "evidence": evidence,
            "evidence_exists": os.path.isfile(os.path.join(root, evidence)),
            "branch": branch}


def read_worktree(root, rel):
    try:
        with open(os.path.join(root, rel), encoding="utf-8") as fh:
            return fh.read()
    except (OSError, UnicodeDecodeError):
        reject("cannot read " + rel)


def permitted_globs(root, evidence):
    if not os.path.isfile(os.path.join(root, evidence)):
        reject("evidence file missing: " + evidence)
    globs, inside = [], False
    for line in read_worktree(root, evidence).splitlines():
        if line.startswith("## "):
            inside = line.strip() == "## Permitted paths"
            continue
        bullet = re.match(r"^- `([^`]*)`\s*$", line)
        if inside and bullet:
            globs.append(bullet.group(1))
    if not globs:
        reject("no '## Permitted paths' globs in " + evidence)
    for g in globs:
        if (not g or "**" in g or g == "path/glob"
                or re.search(r"[*?\[]", g.split("/")[0])):
            reject("unsafe permitted glob in " + evidence)
    return globs


def changed_files(root, base):
    files = set()
    ignored_specs = [":(glob)**/.claude/**", ":(glob)**/CLAUDE.local.md",
                     ":(glob)**/CLAUDE.md"]
    ignored_specs += [":(literal)" + f for f in
                      sorted(PROTECTED_FILES | GUARDED_FILES)]
    ignored_specs += [":(glob)" + d + "**" for d in
                      PROTECTED_DIRS + GUARDED_DIRS]
    ignored_specs += [":(glob)docs/evidence/**", ":(glob)**/.gitignore",
                      ":(glob)**/.gitattributes"]
    nosub = "--ignore-submodules=none"
    for args in (("diff", nosub, "--no-renames", "--name-only", "-z", base,
                  "--"),
                 ("diff", nosub, "--no-renames", "--name-only", "-z",
                  base + "...HEAD", "--"),
                 ("diff", "--cached", "--no-renames", "--name-only", "-z",
                  base, "--"),
                 ("diff", nosub, "--no-renames", "--name-only", "-z", "--"),
                 ("ls-files", "-z", "--others", "--exclude-standard"),
                 ("ls-files", "-z", "--others", "--ignored",
                  "--exclude-standard", "--") + tuple(ignored_specs)):
        code, out = git(root, *args)
        if code != 0:
            reject("git could not list changed files")
        files.update(p for p in out.split("\0") if p)
    return sorted(files)


def is_protected(path, own_evidence):
    return (path in PROTECTED_FILES or path.startswith(PROTECTED_DIRS)
            or os.path.basename(path) == "CLAUDE.md"
            or os.path.basename(path) == "CLAUDE.local.md"
            or "/.claude/" in "/" + path
            or (path.startswith("docs/evidence/") and path != own_evidence))


def is_guarded(path):
    return (path in GUARDED_FILES or path.startswith(GUARDED_DIRS)
            or os.path.basename(path) in (".gitignore", ".gitattributes"))


def is_allowed(path, own_evidence, globs):
    if path in (own_evidence, "docs/state.md"):
        return True
    if is_guarded(path):
        return path in globs
    return any(path.startswith(g) if g.endswith("/")
               else fnmatch.fnmatchcase(path, g) for g in globs)


def printable(path):
    return "".join(c if c.isprintable() else "?" for c in path)


def main(argv):
    command, milestone, item, base = parse_args(argv)
    valid_token(milestone, r"F[0-9]{2}", "milestone")
    valid_token(item, r"A[0-9]{2}", "item")
    code, out = git(None, "rev-parse", "--show-toplevel")
    if code != 0 or not out.strip():
        reject("not inside a git repository")
    root = out.strip()
    trusted = trusted_base(root)
    if base is not None and valid_base(root, base) != trusted:
        reject("base must be the merge-base with main")
    result = scope(root, command, milestone, item, trusted)
    if command != "check-diff":
        print("PASS")
        print(json.dumps(result))
        return
    own = result["evidence"]
    globs = permitted_globs(root, own)
    files = changed_files(root, trusted)
    bad = []
    for path in files:
        if path.endswith("/"):
            bad.append("NESTED-REPO " + printable(path))
        elif is_protected(path, own):
            bad.append("PROTECTED " + printable(path))
        elif is_guarded(path) and path not in globs:
            bad.append("GUARDED " + printable(path))
        elif not is_allowed(path, own, globs):
            bad.append("OUT-OF-SCOPE " + printable(path))
    for path in gitlinks(root):
        bad.append("GITLINK " + printable(path))
    index_lines = index_accepted_lines(root)
    if index_lines is None:
        bad.append("PROTECTED docs/state.md (Accepted slices line)")
    base_line = accepted_lines(committed(root, "docs/state.md", trusted))
    if (accepted_lines(committed(root, "docs/state.md", "HEAD")) != base_line
            or worktree_accepted_lines(root) != base_line
            or (index_lines is not None and index_lines != base_line)):
        bad.append("PROTECTED docs/state.md (Accepted slices line)")
    if bad:
        print("\n".join(bad), file=sys.stderr)
        reject("%d file(s) outside %s scope" % (len(bad), item))
    print("PASS")
    print(json.dumps({"command": command, "milestone": milestone,
                      "item": item, "files_checked": len(files),
                      "base": trusted, "globs": globs}))


if __name__ == "__main__":
    main(sys.argv[1:])
