# RISK-06 attestation: agent and CI isolation (precondition for A02)

**How to complete it:**
- The administrator or security owner fills this in and records each result, with the date, in `docs/evidence/F01-A02.md`.
- Record **pass, fail or n/a, the date and the attesting role only**. Keep specifics in the private administrator record, outside this repository: hostnames, IP addresses, policy contents and account names.
- Never paste a token, key or credential anywhere.

**Part A is about agent containers and Part B is about CI. They are separate attestations.** Passing Part B is not evidence for Part A.

## Part A: agent-container isolation (blocks `/sd-build F01 A02`)

| # | Requirement | How to verify | Result |
|---|---|---|---|
| A1 | Agent sessions run in ephemeral containers that are discarded after the session | Environment description from the provider or platform | |
| A2 | No production, deployment, cloud or customer credentials are present or mounted | Review the environment variables and secret configuration by **name only**; do not print values | |
| A3 | Network egress is restricted independently of the agent: package registries, GitHub and documentation hosts only | A named network policy is in place, and one test request to a non-allowed host is refused | |
| A4 | The agent cannot reach the corporate network or internal hosts | A test request to one internal host is refused | |
| A5 | The agent's GitHub access is limited to this repository and cannot change settings, rulesets, collaborators or secrets | The Claude App's repository access is set to this repository only, and `docs/plan/github-governance.md` §5 still applies | |
| A6 | The agent holds **no merge authority**. All merges are human decisions. Recorded exceptions: PR #41 was merged by the delivery-lead agent on the owner's explicit instruction and ratified as a one-time exception; PR #42 and PR #43 were merged under the owner's explicit delegation, recorded by the Product Owner and not performed by this delivery-lead session. **None of these grants Claude merge authority.** | Procedural attestation. Under §2a this is **not** technically enforced. GitHub records every merge under the owner's account, so agent and human merges cannot be told apart afterwards. | |
| A7 | No real data: synthetic fixtures only; no customer tickets, exports or production logs are given to model sessions | Procedural attestation | |

## Part B: CI isolation (Decision 6; verified in the A02 review)

| # | Requirement | How to verify | Result |
|---|---|---|---|
| B1 | GitHub-hosted ephemeral runners only; no self-hosted runners | Actions settings, and `runs-on` in `ci.yml` | |
| B2 | `pull_request` and `push` triggers only; never `pull_request_target` | `ci.yml` review | |
| B3 | `permissions: {}` at workflow level and `contents: read` per job; no `id-token`, no write scopes | `ci.yml` review; the default workflow token is set to read in settings | |
| B4 | No repository, environment or organisation secrets are used by CI | Settings → Secrets and variables → Actions is empty; `ci.yml` has no `secrets.` references | |
| B5 | Every action is reviewed and pinned to a full commit SHA; every image is pinned by digest | `ci.yml` review | |
| B6 | Approval is required for workflow runs from fork PRs | Actions settings | |
| B7 | No production credentials, cloud identity or corporate network access from CI | The design (`ci.yml`), plus confirming that no cloud OIDC trust has been configured for this repository | |
| B8 | **Unrestricted hosted-runner egress: accepted temporarily** by the Product Owner on 2026-12-07, for synthetic development workloads only. The conditions are B1, B3, B4, B5 and B7: GitHub-hosted ephemeral runners, no production or deployment credentials, a read-only token, no cloud identity, SHA-pinned actions, no corporate network. **It expires before pilot deployment, or when the CI trust boundary changes, whichever comes first.** It does not satisfy Part A. | Confirm that B1, B3, B4, B5 and B7 hold. Record the expiry trigger. | |

## Sign-off

| Field | Value |
|---|---|
| Attesting role(s) | |
| Date | |
| Part A complete | yes / no |
| Part B complete | yes / no (or "at A02 review") |
| B8 accepted by the Product Owner | yes / no, with the review date |
