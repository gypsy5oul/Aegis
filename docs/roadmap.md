# Delivery sequence
One vertical slice per review. Split any slice that cannot be independently tested or rolled back. Each needs a dated brief, owner scope decision, tests, evidence and reviewer. Dependencies follow order unless an ADR explains a change.

| Slice | Demonstration | Cases |
|---|---|---|
| F01 | One synthetic ticket from login to private detail, minimal fixed catalogue, database migration, CI and isolated local environment | R01–03 subset |
| F02 | Department hierarchy and scoped administration, permission revocation, PM, watcher and participant changes | R01, R03–05 |
| F03 | Configurable forms, rejection and recreation, quarantine and download | R02, R08, R17 |
| F04 | Queue, level and skill routing, handover, escalation, weekly roster and missing coverage alerts | R05–07 |
| F05 | Lifecycle, work entries, business clock, durable timers, email and Chat adapters | R09–12, R15 |
| F06 | Ownership transfer, collaboration and scoped reports | R13–16 |
| F07 | Synthetic migration rehearsal, end-to-end regression, restore and private DevOps pilot | R01–17 |
| F08 | Independent assessment, remediation, reconciled cutover and department rollout | R01–17 |

## First slice contract
Use Go with Chi, pgx and sqlc, PostgreSQL, Vite React TypeScript and same-origin BFF as proposed choices. Keep API and worker in one Go module. Evaluate River for jobs in F05. No separate cache, service mesh or message broker required initially. Record dependency versions after compatibility checks. Keep the browser independent of identity tokens.

F01 starts with a disposable local OIDC provider and two seeded identities. Use the same validation path as Keycloak. No test login route or bypass flag. Use synthetic North/DevOps and South/Linux rows. Persist issuer + subject, ticket ID, customer/project relation, team, owner, subject, version, created time and audit event. Derive owner from session. Reject injected owner fields. Create via POST /api/v1/tickets, read via GET /api/v1/tickets/{id} and list via GET /api/v1/tickets. Anonymous API returns 401. Authenticated non-reader and absent object share 404. Test invalid project pairing, request retries, concurrent creation, logout and cross-user list isolation. Refresh must retain the ticket. Disable side effects outside local capture. Roll back by reverting application against additive schema. Exercise real Keycloak in authorised staging before pilot.

## Engineering design
Ticket owner department, support group, assignee, support level, priority and reporter are independent. Use a membership relation with grant provenance. Version policies and store the applied revision. Lock or atomically compare ticket version before transitions. Persist changes, audit entry and outbox together. Routing first filters hard constraints, then ranks skill fit, available capacity and fair rotation. Reserve capacity transactionally, retry conflicts and record candidate rationale. A weekly roster interval is half-open. Alert gaps before activation.
Maintain separate elapsed and business clocks. Store instants in UTC, display IST. Merge overlapping pauses before subtraction. Use a unique job key per ticket, lifecycle generation, event kind and due instant. Recheck state and audience on execution. Handle provider ambiguity with deduplication or reconciliation. Never promise exactly-once email delivery.

## Planning envelope
Previous estimate subject to validation. Treat as a hypothesis. Reforecast using actual effort after F01 and F02, including review, remediation and migration. External assessment lead time is separate.
