# Aegis delivery backlog
Work in milestone order. Each issue depends on the previous issue by default. The lead may document independent work after contract review. Each PR references its stable ID and GitHub issue, includes tests and rollback, and requires fresh human review. Planning tasks supply decision records instead of executable tests. See docs/product.md for the complete R01–R17 cases.

## F01 Foundation and private tickets
- A01 | Approve architecture and threat model | R01 R02 R03 | Record stack decision, trust diagram, risk owners and F01 API contract. Obtain owner decision before coding.
- A02 | Bootstrap Go, React, PostgreSQL and CI | R01 | Reproduce clean builds and migrations. Demonstrate a failing check blocks the candidate.
- A03 | Integrate Keycloak and revocable sessions | R01 | Test valid login, logout, invalid audience, replay, CSRF and revoked sessions.
- A04 | Deliver private ticket creation and retrieval | R02 R03 | Test two identities, invalid project pairing, duplicate submission, list filtering and direct ID denial.

## F02 Organisation and permissions
- A05 | Manage departments and lead groups | R05 | Model multiple leads and scoped administration. Reject cross-team privilege grants.
- A06 | Map customer projects and support levels | R02 R05 R06 | Allow all requesters to select projects. Verify assignment mappings confer no requester access.
- A07 | Manage participants, watchers and PMs | R03 R04 | Cover add, revoke, internal notes, search counts and queued notifications.
- A08 | Audit membership and role changes | R01 R03 R05 | Attribute every grant and revocation. Test stale sessions and offboarding.

## F03 Request intake and evidence
- A09 | Build accessible team-dependent forms | R02 | Verify keyboard use, invalid combinations and server validation after team changes.
- A10 | Enforce P1 confirmation and recreation | R08 | Test missing impact, unchecked outage, rejection reason and linked replacement ID.
- A11 | Secure comments and private notes | R03 R04 | Verify public responses and exports exclude internal content and safely render hostile markup.
- A12 | Quarantine and protect attachments | R17 | Reject unscanned downloads and enforce permissions again after revocation.

## F04 Assignment and on-call
- A13 | Route queues by project and L1–L3 eligibility | R05 R06 | Test skills, leave, required level and missing mappings with lead escalation.
- A14 | Balance workload atomically | R06 | Simulate simultaneous assignments and capacity limits. Record decision and override reasons.
- A15 | Manage weekly department rotations | R07 | Show one primary per department. Test IST handovers, gaps, backup and overrides.
- A16 | Dispatch P1 and escalate missed acknowledgements | R07 R08 | Exercise after-hours paging, absent primary and acknowledgement races using local capture.

## F05 Lifecycle and communications
- A17 | Implement transitions and mandatory work logs | R11 | Reject illegal transitions and missing effort. Audit corrections and concurrent writes.
- A18 | Implement business clocks and pauses | R09 R10 | Verify continuous P1, IST weekday boundaries, overlapping pauses and vendor follow-up.
- A19 | Deliver configurable reminders and Chat updates | R10 R15 | Test immediate requester email, priority intervals, stale jobs, retry limits and audience checks.
- A20 | Resolve and automatically close | R12 | Verify elapsed 24-hour email and 48-hour closure, weekends, duplicate jobs and reopen races.

## F06 Collaboration and reporting
- A21 | Transfer ownership safely | R13 | Preserve ticket ID, SLA, notes policy and effort. Remove prior team access and reroute.
- A22 | Escalate technical level | R06 R13 | Require investigation and work log. Preserve department, clock and escalation history.
- A23 | Coordinate linked tasks | R11 R14 | Verify scoped evidence, parent ownership, blocking tasks and exact effort rollup.
- A24 | Deliver scoped dashboards and exports | R03 R16 | Reconcile totals by customer and department. Test count leaks and spreadsheet formula handling.

## F07 Pilot and migration
- A25 | Rehearse Redmine import | R17 | Import sanitised fixtures twice. Reconcile IDs, private notes, attachment hashes and orphan records.
- A26 | Exercise deployment and recovery | R01 R15 R17 | Validate least privilege, probes, alerts and isolated restore. Record recovery measurements.
- A27 | Run end-to-end regression and load tests | R01–R17 | Attach role matrix, concurrency results, timer recovery and accessible mobile flows.
- A28 | Run limited DevOps pilot | R01–R17 | Confirm one writable system, support roster, rollback owner, pilot feedback and exit decision.

## F08 Production readiness
- A29 | Obtain independent security assessment | R01–R17 | Map applicable ASVS controls to evidence. Keep sensitive findings private and link restricted references only.
- A30 | Remediate and retest release blockers | R01–R17 | Verify fixes on exact candidate digest, signed build, SBOM and no unaccepted blockers.
- A31 | Rehearse changeover and rollback | R01–R17 | Test freeze, delta import, reconciliation, fallback intake and preservation of new writes.
- A32 | Record human release and rollout decisions | R01–R17 | Document approval, phased department rollout, monitoring window, rollback triggers and post-launch review.
