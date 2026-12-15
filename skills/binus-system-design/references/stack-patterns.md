# Designing on the team's stack

The team's systems mostly use: React frontends; .NET backends on Azure Functions or App Service; Cosmos DB or SQL Server; Redis for caching; Event Grid for events; Application Insights for telemetry; Key Vault and App Settings for configuration; Azure DevOps for repos, pipelines and PRs, with dev, UAT and prod environments. Design for this stack unless there is a reason not to, and state that reason as a decision (D-xx). When a repo already does something a certain way, follow it.

Don't name real resource names, URLs or keys in a document that leaves the team. Refer to components by role ("backend Function App for X").

## Choosing where code runs

| Need | Usual choice | Watch out for |
|---|---|---|
| HTTP API with steady traffic, long-lived connections, or heavy startup | App Service | Scale-out rules; settings read at startup |
| Event-driven or scheduled work, bursty HTTP | Azure Functions | Execution time limits and HTTP timeouts on long work; cold start; a timer trigger can run twice or be missed, so make jobs idempotent and record their runs |
| Long or batch work behind an HTTP call | Accept the request, enqueue, process asynchronously, report status | A caller waiting synchronously on a big batch gives up while the work continues, and users see an error for work that succeeded |

## Choosing the data store

| Situation | Usual choice |
|---|---|
| Relational data, joins, reporting, strong constraints | SQL Server |
| Document-shaped data read mostly by one key, flexible schema, high write rate | Cosmos DB |
| Hot read-mostly lookups (master data, configuration) | Redis in front of the store, with an explicit expiry |

**Cosmos DB:**
- Choose the partition key from the access patterns: the main queries should target one partition. Write the access-pattern table first, then pick the key.
- Cross-partition and unfiltered queries cost request units; a broad query at peak can be throttled (HTTP 429). Design queries with filters and projections.
- Store references to master data by stable ID (GUID), never by display name. Names change, get typos fixed, and are duplicated between active and inactive rows; a name stored where an ID belongs breaks every lookup that compares IDs.
- Decide what happens to documents pointing at a master row that becomes inactive.

**SQL Server:**
- Every migration script has a matching rollback script, and both are tested on UAT data first.
- Add indexes for the main queries, and say which query each one serves.

## Caching

- Every cache has an owner, an expiry, and a rule for invalidation. Write how long a change takes to show up on every instance. With per-instance in-memory caches, different instances can disagree for minutes.
- Don't cache per-user authorization decisions longer than the user would accept a revoked right still working.

## Events and integration

- Event payloads have a documented schema with a version field. Consumers must tolerate unknown fields.
- Delivery can repeat: consumers are idempotent (deduplicate by event ID or a business key).
- Serialize the payload once. Serializing an object to a JSON string and then wrapping it again gives consumers a string where they expect an object.
- When a layer between caller and callee rewrites the payload (a hook, middleware, a mapping profile), document the contract on both sides of that layer.

## Authentication and authorization

- Use the sign-in the platform already uses (Microsoft Entra ID or the existing token service) rather than a new mechanism.
- Authorize on the server for every action and every record, not only by hiding buttons. Write the role × action matrix in the document.
- Tokens: say who issues them, who validates them, how keys are rotated, and how instances pick up a rotated key.

## Configuration

- Settings in App Settings, secrets in Key Vault (referenced from App Settings). The document lists names, never values.
- Code that reads configuration once at startup needs a restart of every instance after a change; with several instances, a partial restart causes intermittent failures. Prefer reading through the configuration system at use time, or document the restart in the release steps.
- Feature flags for anything risky or staged by unit or period.

## Observability

- Application Insights: request and dependency telemetry is automatic; add custom events for business milestones (submitted, approved, published) with IDs, not personal data.
- Propagate a correlation ID across components, including through events.
- Check the sampling settings (`host.json` for Functions) so counts that matter aren't sampled away.
- Define at least one alert per critical flow (failure rate, or absence of an expected scheduled run).

## Environments and release

- Dev → UAT → prod. Prod gets a reviewed selection of changes, not a merge of dev; keep each change independently releasable.
- Deploy backend before frontend when the frontend depends on a new API; keep the API backward-compatible during the window between them.
- Data fixes and migrations: dry-run, backup, approval, run, verify that other fields didn't change, rerun to confirm idempotency. UAT first.
- UAT-only helpers (test logins, shortcuts) must be impossible to ship to prod by design: separate configuration, not code paths guarded by a comment.
