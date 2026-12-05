# First message to Claude Code
Act as the principal engineer for our internet-facing employee service desk. Run a planning and design session only. Use Opus as the main coordinator. Read CLAUDE.md, docs/state.md, docs/product.md, docs/roadmap.md, docs/security.md and docs/operations.md. Inspect the working tree, existing instructions and available agent definitions. Do not inspect environment values or credentials. Keep all existing work intact.

Our goal is a safe Redmine replacement for corporate requesters and multiple engineering teams. Make the first deliverable a small, verifiable path from Keycloak login through creating and privately retrieving one synthetic ticket. Preserve the later routing and lifecycle requirements without building them now.

1. Summarise the confirmed rules with requirement IDs. Identify assumptions separately. In particular, distinguish permission to submit for any customer from permission to read someone else's ticket.
2. Dispatch architecture-lead to propose boundaries, schema constraints, API contracts and a concurrency model for the first slice. Ask for one reason to reject the proposed stack and a lower-complexity alternative. Dispatch security-lead independently to map threats, abuse cases, data egress, privilege changes and testable controls. Give both the same baseline. Neither edits files.
3. Ask test-engineer for a plan only covering two requesters, a watcher, an unrelated engineer, an on-call handover and a stale reminder. Require concrete inputs, observable outcomes and which stage implements each. No code generation.
4. Reconcile findings. Write docs/plan/foundation.md with scope, trust diagram, data ownership, failure modes and rejected alternatives. Write docs/plan/F01.md with a file map, synthetic fixtures, API examples, migration approach, expected denial responses, acceptance tests, CI jobs and rollback. Use templates/decision.md for the proposed stack ADR. Create docs/plan/risks.md with owner roles and release blockers.
5. Ask review-lead to inspect the drafts against the baseline, then resolve discrepancies. Ask docs-editor for a concise operator summary. Record actual work, remaining questions, paths and next step in docs/state.md. Do not mark anything approved.
6. Finish with a short decision memo. List no more than three decisions that genuinely block F01, your recommended answers, and what can safely wait. Report agents used, any unavailable agent, files changed, risks, and the exact follow-up command after approval.

Do not install packages, create application code, contact external systems, commit, push or deploy. Stop at the foundation review. If planning files already exist, reconcile them rather than starting over.

## Aegis GitHub coordination
Read docs/backlog.md. Begin with F01 / A01 only. Check the local branch and base revision. Use the stable A-number to match any supplied GitHub issue. Do not infer GitHub issue numbers. Produce a draft PR summary with traceability to A01, open questions and an independent review checklist. Never close or update remote issues on your own. Record the next eligible issue only after its dependency is accepted.
