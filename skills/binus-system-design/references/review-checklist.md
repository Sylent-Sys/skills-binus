# Review checklist

Go through this before handing the document over. Fix what you can; list the rest as open questions or risks.

## Completeness

- [ ] The request is quoted, and the scope says what is out as clearly as what is in.
- [ ] Every human role in the role table appears in at least one FR and in the security matrix; every system actor (job, external system) appears in the architecture or interaction section.
- [ ] Every FR has acceptance criteria, including at least one unhappy path where one exists.
- [ ] Every business rule has a source. Rules you inferred are assumptions (A-xx), not rules.
- [ ] Every status field has a state diagram, and every transition says who triggers it.
- [ ] Period boundaries are handled: what happens to open items when the period closes.

## Traceability

- [ ] Every FR is realised somewhere in the design (sequence, API, data or UI section) and tested in at least one T-xx.
- [ ] Every BR is enforced somewhere you can name (API validation, database constraint, job) and tested.
- [ ] Every NFR has a way to verify it.

## Design soundness

- [ ] The data model answers the main screens' queries; for Cosmos DB, those queries hit one partition.
- [ ] References to master data are stored by ID, and inactive master rows are handled.
- [ ] Every write that can be retried (by the user, a client, a job or an event) is idempotent.
- [ ] Long-running work doesn't hold an HTTP request open.
- [ ] Every integration says what happens when the other side is down or slow.
- [ ] Each cache says how long a change takes to reach every instance.
- [ ] Configuration that is read at startup is called out in the release steps.

## Security and privacy

- [ ] Authorization is enforced on the server for each action and record.
- [ ] Only the personal data the feature needs is collected; visibility, retention and audit are stated.
- [ ] Secrets are named, never written; they live in Key Vault.
- [ ] Inputs that reach queries, files or HTML are validated or encoded (injection, path traversal, XSS).
- [ ] Nothing meant only for UAT or testing can reach prod.

## Release

- [ ] Deployment order and backward compatibility between backend and frontend are stated.
- [ ] Every data migration has dry-run, backup, verification and rollback.
- [ ] There is a way back if the release fails, and someone who decides to use it.
- [ ] Monitoring and at least one alert cover the critical flow from day one.

## Decisions and open items

- [ ] Each decision lists at least two options and the consequence accepted.
- [ ] Blocking questions are marked and addressed to a person or role.
- [ ] The assumptions that would change the design most if wrong are at the top of the list, and what you couldn't verify is listed under them.
- [ ] Sections that depend on an open blocking question say so instead of guessing details.
- [ ] Fixes on the deployed branch that the development branch lacks are listed as a release prerequisite.
- [ ] No placeholders, no TODO, no real personal data or secrets in examples.
