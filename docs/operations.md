# Operate the SDLC
## GitHub controls to implement in F01
Protect main and release tags. Disable direct pushes. Require successful pipelines, independent review and security-owner review of sensitive paths. Validate actual coverage of approval rules with a disposable PR. Restrict who can change CI or GitOps configuration. Never expose protected secrets to untrusted branch jobs. This kit does not configure GitHub.

| Stage | Evidence to retain | Block on |
|---|---|---|
| Validate | Kit checks, contract lint, locked dependencies, secret scan | Drift or credential |
| Test | Go vet, unit and race results, TS type checks, UI tests, real PostgreSQL migration and integration results | Failure, missing required job or flaky critical case |
| Verify | Playwright role matrix, isolated OIDC, file scanner failure, timer and retry tests | Access leak or wrong transition |
| Supply chain | SAST, dependency and image reports, SBOM, provenance, immutable artifact digest | Unresolved release blocker |
| Stage | Approved GitOps promotion, synthetic smoke and negative cases, rollback rehearsal | Wrong digest, restore failure or missing evidence |
| Release | Human decision, incident contact, agreed monitoring window | Unknown required gate |

Add stage checks as corresponding features land. Keep production gated until all apply. Pin tool and image versions after verification. Promote the same signed digest. Keep CI evidence tied to commit and digest. Never give development agents deployment credentials.

## Pilot and recovery
Run non-root API and worker with separate identities, resource bounds, private PostgreSQL and object storage, deny-by-default network rules and restricted egress. Track API errors, authorization denials, queue age, stale jobs, scan backlog, unassigned P1, delivery failures and roster gaps. Send synthetic alerts to capture only until an approved staging test. Define alert owners and thresholds before pilot.
Rehearse a Redmine import with sanitised fixtures first. Map identities using approved directory records, preserve original IDs, UTC timestamps, restricted notes and attachments. Quarantine unmapped identities. Compare counts by project/status, hashes and visibility samples. A second run must create zero duplicates. Disable replay notifications.
Cut over one department at a time. Name a single writable system per cohort. Record freeze time, backup, final delta, reconciliation and sign-off. On access leakage stop exposure and revoke sessions. On missed P1 or data loss suspend cutover, route intake to the agreed fallback, preserve new writes and reconcile before reopening Redmine. Revert the app digest against compatible schema. Restore to an isolated database and verify before any data replacement. Record actual recovery times.
