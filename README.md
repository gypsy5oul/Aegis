# Aegis | Engineering service desk

[Delivery backlog](docs/backlog.md) · [Product requirements](docs/product.md) · [Claude handover](FIRST-SESSION.md)

## Start from GitHub
Use Git, Python 3.9+ and Claude Code in a clean development environment with synthetic data only. Inspect .claude before trusting the checkout.

```bash
git clone https://github.com/gypsy5oul/Aegis.git
cd Aegis
python3 scripts/check_kit.py
git switch -c plan/foundation
claude --model opus
```

In Claude Code check /model, /agents and the slash menu. Expect eight project agents and six sd-* skills. Check for forced model overrides or user-level name collisions. Restart from this root if discovery fails. If a model is unavailable, disclose it before substituting. Paste FIRST-SESSION.md OR run /sd-plan once. Both start the same planning session.

## Working rhythm
1. Review the resulting foundation brief and decide the pilot scope. Record owner and decision in docs/state.md yourself. Keep proposed values labelled.
2. Create a local feature branch from the reviewed baseline. Run /sd-build F01 A02 after approval (milestone and item). Inspect every requested permission. Work on one slice per branch. Build, review and close are gated by scripts/sd_scope.py to that one item and its recorded issue. Its check-diff command enforces the item's declared permitted paths, which are declared in the evidence file and checked at review.
3. Use /sd-review F01 A02 in a fresh Opus session. Fix findings via /sd-build F01 A02 and repeat review. Run /sd-close F01 A02 for documentation and a draft pull request. Humans review, commit, push and merge.
4. Start subsequent sessions with /sd-resume. Use /sd-release pilot only when the candidate exists. These commands are interactive instructions. GitHub protection and independent people enforce approvals.
5. Read docs/roadmap.md for order, docs/product.md for tests, docs/security.md for release criteria and docs/operations.md for CI and cutover.

## Model budget
Opus coordinates and resolves design or review issues. Sonnet owns all code including tests, SQL, pipelines and deployment manifests. Haiku drafts prose. Keep one writer active. Give each specialist only the relevant IDs, files and constraints. End a session after a reviewed slice. Preserve progress in Git before changing sessions. No fixed token or time guarantees.

## Reference
[Claude agents](https://code.claude.com/docs/en/sub-agents) · [Skills](https://code.claude.com/docs/en/skills) · [Model aliases](https://code.claude.com/docs/en/model-config) · [ASVS](https://asvs.owasp.org/)
