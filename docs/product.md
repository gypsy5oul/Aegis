# Product baseline • V1
Public internet, corporate employees only. Measure peaks across all departments before sizing. Redmine is the incumbent. Change management, external users, autonomous remediation and AI routing are outside V1.

## Testable requirements
Each row describes an observable acceptance case. Use fake customers North and South, two requesters A/B, DevOps D, Linux L and two independent browser sessions.

| ID | Rule and acceptance case |
|---|---|
| R01 | Central Keycloak brokers Google Workspace. Unauthenticated API calls fail. An authenticated employee can select either customer and project without project membership. Disabled employees lose access within the agreed revocation target. |
| R02 | A selects team, customer, project, environment, category, priority and impact as applicable. DevOps and Linux expose different forms. The API rejects a Linux-only category submitted to DevOps. |
| R03 | A sees own and participating tickets. B cannot discover A's ticket by ID, search, count, export, attachment or notification. Add B as participant, confirm scoped access, remove B and verify denial again. |
| R04 | Support adding a PM and watchers. Proposed safe default is ticket-only public content, watcher read-only, PM can comment. No automatic project-wide access. Internal notes stay private even in emails. Audit every change. |
| R05 | Departments include DevOps, Linux, Network and Hardware. Map projects to lead-managed groups with one or more leads and engineers. Leads, managers and admins manage within delegated scope. A lead cannot grant themselves another department. |
| R06 | Store L1/L2/L3 independently of priority. A routine L3 request stays low priority. Route to the chosen department queue, mapped group, required level and skills. Respect leave and capacity. Log why an eligible engineer won. No match leaves a visible queue item and alerts the lead. |
| R07 | One weekly primary per department across groups, configured in-app in IST. Prevent overlap and surface gaps. At a handover instant only the incoming shift applies. P1 routes immediately to duty engineer, with explicit missing-coverage escalation. |
| R08 | P1 opens mandatory production-down checkbox and business impact. Reject unchecked, blank or nonproduction submissions server-side. Display “P1 is for a production outage. If the service is not down, support will reject this ticket and you must create a new one at the correct priority.” Record rejection reason and preserve original. Recreate with a new linked ID. |
| R09 | P1 clock runs continuously. All others count Monday–Friday 08:00–20:00 Asia/Kolkata. With an illustrative eight-hour target, Friday 19:00 ends Monday 15:00 without holidays. Friday 20:00 contributes zero. Actual targets remain undecided. |
| R10 | Pending Requester pauses resolution, sends the question immediately by email and schedules configurable reminders by priority. A valid requester reply resumes once and suppresses obsolete jobs. Pending Vendor also pauses with reason and follow-up. Track wall time independently. Internal dependencies continue by default. |
| R11 | Each contributing engineer logs work. Reject resolution without required positive effort and resolution summary. Preserve attributable corrections. Roll up 30 minutes parent plus 20 minutes child once as 50 minutes. |
| R12 | Engineer resolves. Email reporter after 24 elapsed hours with exact closure timestamp. Close after 48 elapsed hours even on weekends. Reopen at hour 23 or 47 cancels outstanding actions. A new resolution starts a fresh cycle. Duplicate jobs have no duplicate business effect. |
| R13 | Transfer from D to L preserves ID, original clock, effort and history. Require handover. Recompute access and assignment atomically. Old owner loses team-derived access. Distinguish technical escalation within the department. |
| R14 | Collaboration retains D as owner. L receives a scoped child task with its own assignee and work logs. L cannot read unrelated parent notes. Required tasks block parent resolution. |
| R15 | Google Chat and email carry minimal permitted updates. Recheck rights at dispatch. A removed watcher receives no queued details. Delivery failure is visible and retryable. |
| R16 | Scoped reports cover customer effort, team queues, SLA breaches, pause durations, transfers, on-call demand and escalation levels. Aggregates and exports obey the same authorization as detail views. |
| R17 | Attachments remain quarantined until scanned. Deny unknown scan status. Test blocked download after permission loss. Imported records preserve original references and private notes. |

## Decisions to record before affected release
Proposed defaults are editable. Confirm PM scope, who may add watchers, department versus group queue visibility, escalation fallback and reclassification authority. Agree targets for acknowledgement, first human response and resolution separately. Confirm holiday exclusion, pause eligibility for P1, reopened-clock accounting, after-closure policy, reminder limits and on-call handover time. No automatic closure for Pending Requester by default. Confirm retention, migration scope and recovery objectives with owners. Do not delay unrelated work.
