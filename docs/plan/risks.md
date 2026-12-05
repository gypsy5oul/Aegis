# Aegis risk register

**Status: PROPOSED.** F01 / A01, base `85f8858`, dated 2026-12-05.

- Owners are **roles**, to be filled with named humans by the product owner. Agents own no risk decisions (CLAUDE.md "Keep risk decisions outside agent control").
- Lower-risk exceptions need an accountable human, scope, expiry and mitigation (docs/security.md).

**Blocker levels:**

| Level | Meaning |
|---|---|
| **F01** | Blocks acceptance of the named F01 item |
| **Pilot** | Blocks F07 internet-facing pilot |
| **Prod** | Blocks F08 production rollout |
| — | Tracked only |

## Register

| ID | Risk | Likelihood / impact | Mitigation and evidence | Owner role | Blocks |
|---|---|---|---|---|---|
| RISK-01 | A Google Workspace suspension does not reach Keycloak or end the brokered SSO session, so a disabled employee keeps access beyond the target (R01). | Medium / High | ADR-0001 D6 (revalidation + kill switch). Keycloak-side sync or SSO max lifetime ≤ target, or an offboarding runbook. Verify in staging. | Identity administrator + security owner | **Pilot** (mechanism: F01/A03) |
| RISK-02 | Revocation target value is undecided (C4). | High / Medium | Configurable; 15 min placeholder. T-09 parametrised. | Product owner + security owner | **Pilot** |
| RISK-03 | Read and submit permissions get conflated (C2 vs C3), so cross-requester disclosure follows. | Medium / High | Separate policy actions, single scoped predicate, SC-12/13/14/20, two-identity Playwright matrix. | Engineering lead | **F01/A04** |
| RISK-04 | The `owner` name is read as owner department in F06, which breaks or widens access. | Medium / High | Rename to `reporter_principal_id`. `department_id` is never an access predicate. | Architecture owner | **F01/A04** (naming must be in the contract) |
| RISK-05 | GitHub branch protection, required checks and CODEOWNERS for CI, `.claude`, migrations and authorisation are not configured. The kit does not configure GitHub. | High / High | Human configures them. Prove with a disposable failing PR (A02 GATE). | Repository administrator | **F01/A02** |
| RISK-06 | Writer agents have Bash. There is no repo-level deny list, and isolation depends on the harness and container. | Medium / High | Credential-free containers, independent egress restriction, review of every diff, no unreviewed installs. | Platform owner + security owner | **F01/A02** (environment attestation) |
| RISK-07 | npm and Go supply chain (install scripts, typosquats, unpinned actions or images). | Medium / High | ADR-0001 dependency review, lockfiles, `--ignore-scripts`, digest and SHA pins, govulncheck, secret scan. Fallback to server-rendered UI if the npm set is rejected. | Engineering lead + security owner | **F01/A02** |
| RISK-08 | Ticket text leaks via logs, traces, PostgreSQL error DETAIL or CI artifacts. | Medium / High | SC-17 canary over all sinks. `PgError.Detail` never logged. Short artifact retention. | Engineering lead | **F01/A04** |
| RISK-09 | Personal data in `principal`, sessions, audit and logs has no approved retention or offboarding policy. | Medium / Medium | Data-ownership table (foundation.md §5). Owner decision. | Privacy/data owner | **Pilot** |
| RISK-10 | The "separate restricted audit sink" (docs/security.md) is not designed. F01 uses an in-DB, insert-only table. | Medium / Medium | Design export to a restricted sink before pilot. | Security owner + platform owner | **Pilot** |
| RISK-11 | A global `display_number` leaks organisation-wide ticket volume (count inference, R03). | High / Low | Accept, or switch to random short codes. ADR-0001 D3. | Product owner + security owner | **F01/A04** (accept or reject before contract freeze) |
| RISK-12 | RLS is deferred, so one unscoped query could leak tickets (security-lead dissent). | Low in F01 / High later | Prerequisites in F01, SC-20 test. RLS decision in the F02 ADR before memberships. | Architecture owner + security owner | **F01/A04** (deferral accepted with SC-20); **F02** (enablement decided before A07 coding) |
| RISK-13 | Local Keycloak fidelity differs from central Keycloak (version, MFA, redirect URIs, back-channel logout). | Medium / Medium | Pin the version to match central. Exercise real Keycloak in authorised staging. | Identity administrator | **Pilot** |
| RISK-14 | Encrypted refresh tokens and ID tokens (ID tokens hold name and email, for the logout hint) stored in PostgreSQL are a new sensitive asset (D5/D6). | Low / High | Envelope encryption with an app key via a secret reference. Key rotation runbook. Owner approval of the trust-boundary change. | Security owner | **F01/A03** (approval) |
| RISK-15 | Ingress TLS, rate limiting and host allowlist are not yet designed for the real environment. | Medium / High | OpenShift manifests and ingress config in a later slice (deploy/CLAUDE.md). | Platform owner | **Pilot** |
| RISK-16 | No independent security assessment has been done yet. | — / High | F08/A29. Critical and high findings block. | Security owner | **Prod** (and internet launch) |
| RISK-17 | Planning estimates are unvalidated (docs/roadmap.md "Planning envelope"). | High / Medium | Reforecast after F01 and F02 using actual effort. | Product owner | — |
| RISK-18 | This session's planning files are uncommitted in an ephemeral cloud container (FIRST-SESSION.md and CLAUDE.md forbid agent commits and pushes). | High / Medium | A human reviews, commits and pushes (README "Humans review, commit, push and merge"). | Product owner | — |
| RISK-20 | No MFA policy is confirmed for Keycloak (docs/security.md, Keycloak→BFF row). | Medium / High | Configure and verify in authorised staging. | Identity administrator + security owner | **Pilot** |
| RISK-21 | A Keycloak outage logs users out after the revalidation grace period, or a long grace period weakens revocation (ADR-0001 D6). | Medium / Medium | Bounded grace that never exceeds the target. T-09c. Owner chooses the trade-off. | Product owner + security owner | **F01/A03** (decision) |
| RISK-19 | GitHub issue #1 ↔ A01 mapping is owner-supplied and not verified, and no issue numbers are known for A02–A04. | Medium / Low | Owner confirms. FIRST-SESSION.md says not to infer issue numbers. | Product owner | **F01/A02** (traceability) |

## Release blockers summary

| Gate | Blockers |
|---|---|
| F01 acceptance | RISK-03, -04, -05, -06, -07, -08, -11, -12 (deferral), -14, -19, -21. Every SC/T case in F01.md §8 passes on the candidate commit, with evidence. Independent review by review-lead and security-lead in a fresh session, then a human merge. |
| Pilot | RISK-01, -02, -09, -10, -13, -15, -20, plus the docs/operations.md stage gates. |
| Production | RISK-16. No unaccepted critical or high findings, restore evidence, a signed digest, and a human release decision. |
