"""Offline structural check for the shipped Claude Code kit. Python 3.9+."""
from pathlib import Path
import re
from collections import Counter
root = Path(__file__).resolve().parents[1]
def require(ok, message):
    if not ok:
        raise SystemExit("FAIL " + str(message))
def read(path):
    p = root / path
    require(p.is_file(), p)
    return p.read_text(encoding="utf-8")
def meta(path):
    parts = read(path).split("---\n", 2)
    require(len(parts) == 3 and not parts[0] and parts[2].strip(), path)
    return dict(line.split(": ", 1) for line in parts[1].splitlines())
for p in ["CLAUDE.md", "FIRST-SESSION.md", "README.md", "docs/state.md",
          "docs/security.md", "docs/operations.md", "backend/CLAUDE.md",
          "web/CLAUDE.md", "deploy/CLAUDE.md", "templates/decision.md",
          "templates/evidence.md", "templates/merge.md", "scripts/sd_scope.py",
          "docs/issues.md"]:
    require(read(p).strip(), p)
models = Counter()
for p in (root / ".claude/agents").glob("*.md"):
    a = meta(p)
    require(a["name"] == p.stem and p.stem in read("CLAUDE.md"), p)
    models[a["model"]] += 1
    if a["model"] != "sonnet":
        require(a["tools"] == "Read, Glob, Grep", p)
require(models == Counter(opus=3, sonnet=4, haiku=1), models)
for name in "plan build review close resume release".split():
    s = meta(".claude/skills/sd-" + name + "/SKILL.md")
    require(s["name"] == "sd-" + name and s["disable-model-invocation"] == "true", name)
for name in "build review close".split():
    path = ".claude/skills/sd-" + name + "/SKILL.md"
    require(meta(path)["argument-hint"] == "<milestone> <item>", path)
    require("scripts/sd_scope.py" in read(path), path)
require("## Permitted paths" in read("templates/evidence.md"), "templates/evidence.md")
for key, n, path in [("R",17,"docs/product.md"),("F",8,"docs/roadmap.md")]:
    ids = re.findall(r"^\| (" + key + r"\d\d) \|", read(path), re.M)
    require(ids == [f"{key}{i:02}" for i in range(1,n+1)], ids)
print("PASS 8 agents, 6 workflows (3 issue-scoped), 17 requirements, 8 slices and core files. Static checks only.")
