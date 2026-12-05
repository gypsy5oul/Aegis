# Aegis risk register

**Status:** proposed register, updated 2026-12-05 with the Product Owner's decisions and findings. Each owner decision is labelled. F01 tracking #33, A01 #1, A02 #3.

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
| RISK-01 | A Google Workspace suspension does not reach Keycloak or end the brokered SSO session, so a disabled employee keeps access beyond the target (R01). | Medium / High | ADR-0001 D6 (revalidation + kill switch). Keycloak-side sync or SSO max lifetime ≤ target, or an offboarding runbook. Verify in staging. | Identity administrator + security owner | **Pilot.** Owner decision: Google Workspace suspension propagation through Keycloak must be **tested end to end before pilot**. Mechanism is built in F01/A03. |
| RISK-02 | Revocation target value (C4). | Low / Medium | **Value decided by the owner 2026-12-05:** 15 min maximum, 5 min revalidation interval. **Stays open until it is verified** by T-09, T-09c and T-44 in A03. | Product owner + security owner | **F01/A03** (verification); **Pilot** |
| RISK-03 | Read and submit permissions get conflated (C2 vs C3), so cross-requester disclosure follows. | Medium / High | Separate policy actions, single scoped predicate, SC-12/13/14/20, two-identity Playwright matrix. | Engineering lead | **F01/A04** |
| RISK-04 | The `owner` name is read as owner department in F06, which breaks or widens access. | Medium / High | Rename to `reporter_principal_id`. `department_id` is never an access predicate. | Architecture owner | **F01/A04** (naming must be in the contract) |
| RISK-05 | GitHub branch protection, required checks and CODEOWNERS for CI, `.claude`, migrations and authorisation are not configured. The kit does not configure GitHub. | High / High | Human configures them. Prove with a disposable failing PR (A02 GATE). | Repository administrator | **F01/A02** |
| RISK-06 | Writer agents have Bash. There is no repo-level deny list, and isolation depends on the harness and container. | Medium / High | Credential-free containers, independent egress restriction, review of every diff, no unreviewed installs. | Platform owner + security owner | **F01/A02** (environment attestation) |
| RISK-07 | npm and Go supply chain (install scripts, typosquats, unpinned actions or images). | Medium / High | ADR-0001 dependency review, lockfiles, `--ignore-scripts`, digest and SHA pins, govulncheck, secret scan. Fallback to server-rendered UI if the npm set is rejected. | Engineering lead + security owner | **F01/A02** |
| RISK-08 | Ticket text leaks via logs, traces, PostgreSQL error DETAIL or CI artifacts. | Medium / High | SC-17 canary over all sinks. `PgError.Detail` never logged. Short artifact retention. | Engineering lead | **F01/A04** |
| RISK-09 | Personal data in `principal`, sessions, audit and logs has no approved retention or offboarding policy. | Medium / Medium | Data-ownership table (foundation.md §5). Owner decision. | Privacy/data owner | **Pilot** |
| RISK-10 | The "separate restricted audit sink" (docs/security.md) is not designed. F01 uses an in-DB, insert-only table. | Medium / Medium | Design export to a restricted sink before pilot. | Security owner + platform owner | **Pilot** |
| RISK-11 | A global `display_number` leaks organisation-wide ticket volume (count inference, R03). | High / Low | Accept, or switch to random short codes. ADR-0001 D3. | Product owner + security owner | **F01/A04** (accept or reject before contract freeze) |
| RISK-12 | RLS is deferred, so one unscoped query could leak tickets (security-lead dissent). | Low in F01 / High later | Prerequisites in F01, SC-20 test. **Owner decision:** deferral accepted for F01 only. **ARCH-REQ-F02-RLS:** an RLS architecture review (architecture-lead and security-lead) with an owner-approved ADR before the F02 multi-team permission model is finalised. | Architecture owner + security owner | **F01/A04** (deferral accepted with SC-20, owner 2026-12-05); **F02** (ARCH-REQ-F02-RLS before the permission model is finalised) |
| RISK-13 | Local Keycloak fidelity differs from central Keycloak (version, MFA, redirect URIs, back-channel logout). | Medium / Medium | Pin the version to match central. Exercise real Keycloak in authorised staging. | Identity administrator | **Pilot** |
| RISK-14 | Encrypted refresh tokens and ID tokens (ID tokens hold name and email, for the logout hint) stored in PostgreSQL are a new sensitive asset (D5/D6). | Low / High | Envelope encryption with an app key via a secret reference. Key rotation runbook. **Owner approved encrypted server-side refresh-token storage on 2026-12-05.** ID-token storage for the logout hint is **not** explicitly covered by that decision and is **pending owner confirmation**. | Security owner | **F01/A03** (key-management design) |
| RISK-15 | Ingress TLS, rate limiting and host allowlist are not yet designed for the real environment. | Medium / High | OpenShift manifests and ingress config in a later slice (deploy/CLAUDE.md). | Platform owner | **Pilot** |
| RISK-16 | No independent security assessment has been done yet. | — / High | F08/A29. Critical and high findings block. | Security owner | **Prod** (and internet launch) |
| RISK-17 | Planning estimates are unvalidated (docs/roadmap.md "Planning envelope"). | High / Medium | Reforecast after F01 and F02 using actual effort. | Product owner | — |
| RISK-18 | Planning work could be lost from the ephemeral container. | — | **Closed:** committed and pushed to `ccr-82fdc3d9-x4bdv3` on the owner's explicit instruction (`514dcec` and later). | Product owner | — |
| RISK-20 | No MFA policy is confirmed for Keycloak (docs/security.md, Keycloak→BFF row). | Medium / High | Configure and verify in authorised staging. | Identity administrator + security owner | **Pilot** |
| RISK-21 | A Keycloak outage logs users out after the revalidation grace period, or a long grace period weakens revocation (ADR-0001 D6). | Medium / Medium | **Owner decision:** grace is measured from the last successful identity validation, and failed refreshes never extend it. Hard cutoff at +15 min. F01.md §5.6, T-09c and T-09e. | Product owner + security owner | **F01/A03** (verify) |
| RISK-19 | GitHub issue traceability. | Low / Low | **Owner verified on 2026-12-05:** A01 = #1, A02 = #3, F01 tracking = #33. A03 and A04 numbers are still to be supplied, not inferred. | Product owner | **F01/A03, A04** (numbers needed before those branches) |
| RISK-22 | Without back-channel logout, an IdP-initiated logout reaches Aegis only at the next revalidation (≤ 5 min). | Medium / Medium | **Owner decision:** evaluate Keycloak back-channel logout before production. `idp_sid` is stored from A03. | Identity administrator + security owner | **Prod** (evaluation recorded) |
| RISK-23 | Security telemetry is flooded, or denials go undetected. | Medium / Medium | SC-24: rate-limited structured events with suppression summaries and complete counters (F01.md §5.7). Alert thresholds set before pilot. | Security owner | **F01/A03–A04** (SC-24); **Pilot** (thresholds) |
| RISK-24 | A lost refresh response under token rotation forces the user to sign in again. | Low / Low | Fail-closed behaviour (F01.md §5.6). Monitor `session_revoked_total{reason}`. **Acceptance is proposed and awaits the owner; an agent cannot accept a risk.** | Security owner | **F01/A03** (owner acceptance) |
| RISK-25 | Audit and security events are conflated, causing either incomplete audit or audit-table amplification. | Low / Medium | SC-25 separation contract (F01.md §5.8), T-43 | Engineering lead | **F01/A03–A04** |

## Release blockers summary

| Gate | Blockers |
|---|---|
| F01 acceptance | RISK-03, -04, -05, -06, -07, -08, -11, -12 (deferral accepted), -14, -19, -21, -23, -25. Every SC/T case in F01.md §8 passes on the candidate commit, with evidence. Independent review by review-lead and security-lead in a fresh session, then a human merge. |
| Pilot | RISK-01, -02, -09, -10, -13, -15, -20, plus the docs/operations.md stage gates. |
| Production | RISK-16, RISK-22 (back-channel logout evaluation). No unaccepted critical or high findings, restore evidence, a signed digest, and a human release decision. |
