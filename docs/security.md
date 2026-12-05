# Trust boundaries and release gates
Target OWASP ASVS 5.0.0 Level 2. Map applicable versioned requirements to tests and evidence during planning. No compliance claim. Use [ASVS](https://asvs.owasp.org/), [OWASP authorization](https://cheatsheetseries.owasp.org/cheatsheets/Authorization_Cheat_Sheet.html) and [file upload guidance](https://cheatsheetseries.owasp.org/cheatsheets/File_Upload_Cheat_Sheet.html).

| Boundary | Design | Required failure test |
|---|---|---|
| Browser to ingress | TLS, allowlisted hosts, rate and size limits, CSP, no public diagnostics | Unexpected host and oversized payload rejected |
| Keycloak to BFF | Approved issuer, code + PKCE, state, nonce, strict redirect, signature, audience and expiry validation, MFA policy | Wrong issuer, replay and expired response fail |
| Browser session | Opaque rotated server session, Secure HttpOnly SameSite cookie, CSRF token and origin checks, idle and absolute expiry | Cross-origin write, fixed session and post-logout replay denied |
| Object access | Deny by default, server-side action and resource checks, scoped queries and response DTOs | Direct object, nested comment, attachment, count and export isolation |
| Rich content | Prefer plain text. Sanitize approved markup. No arbitrary server URL fetching. Neutralise formula cells in spreadsheet exports | Stored markup remains inert |
| Files | Private random keys, type and size allowlists, scanner quarantine, authenticated download | Timeout or unknown result remains inaccessible |
| Worker | Least privilege, retry cap, dead-letter alert, recheck grants | Revoked recipient and stale job suppressed |
| Operations | Redacted structured logs, separate restricted audit sink, no ticket text in metrics | Synthetic secrets absent from traces, logs and errors |

## Human controls
Isolate agent workspace and CI runners from production networks and credentials. Read-only reviewer tools do not make a security sandbox. Restrict egress independently. Never feed real exports to model sessions. Review third-party scripts and dependencies before execution. Changes to CI, agents, authorization, secrets, migrations and trust boundaries require independent code-owner review. Require independent security assessment before internet launch. Block critical/high findings, unresolved access-control failures, missing restore evidence or untested release controls. Document lower-risk exceptions with accountable human, scope, expiry and mitigation. Revoke sessions and verify access loss after role changes and offboarding.
