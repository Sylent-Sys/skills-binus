# Evidence and the incident report

## Evidence files

Keep one working folder per incident outside any repo, for example `<temp>/incident-<short-name>/`. For each piece of evidence, save:

- `E<n>-<topic>.query.txt`: the exact query, command or code excerpt, with the ref or commit and the time it ran (UTC).
- `E<n>-<topic>.raw.json` (or `.csv`, `.txt`): the raw output. It stays local and is never attached.
- `E<n>-<topic>.json`: the sanitized copy from `scripts/Protect-Evidence.ps1`. Only this one may be attached or quoted.

Number evidence in the order the reader needs it, not the order you found it. One evidence item proves one thing. If an item needs a paragraph to explain, split it.

Put the query text in the report next to its evidence item; it rarely contains personal data, though check IDs in its filters. Attach only the sanitized outputs.

Some findings arrive without raw output, for example counts from an earlier session or a colleague. Cite them as "from the earlier investigation, query not attached", don't present them as verified, and list what is missing under limitations so someone can rerun it.

## Removing personal data

Run the script on the raw files, read what it reports, and check the sanitized output yourself:

```powershell
pwsh -NoProfile -File <skill-dir>/scripts/Protect-Evidence.ps1 -Path <folder-or-files> -OutDir <folder>/sanitized
pwsh -NoProfile -File <skill-dir>/scripts/Protect-Evidence.ps1 -Path <folder>/sanitized -ScanOnly
```

`-Path` takes one folder, or several files as one comma-separated string. The output folder is marked, so processing its parent folder later skips it.

The script masks values of sensitive field names (names, emails, phone numbers, student and staff IDs and codes, titles, grades, passwords, tokens, connection strings, meeting links) and, in all text, email addresses, phone numbers, JWTs, keys and meeting URLs. It can't recognise a name in free text or every local ID format. Add case-specific fields with `-ExtraKey`, for example `-ExtraKey 'examinerName,score'`, and read the sanitized files before you attach them. `-RedactNumbers` also masks other 10-digit numbers, such as durations; that is noisy but safe.

IDs that the reader needs to act on, such as record GUIDs for a fix, may stay. People-identifying values may not.

## Interim answer (before you have access)

When the investigation is just starting, or you lack repo, data or log access, answer with this instead of waiting:

1. **Advice first:** what not to do yet (for example, don't apply a proposed fix whose cause isn't proven) and what to send now (Q1 for Infra).
2. **Framing:** symptom, occurrences in WIB and UTC, scope, what is known.
3. **Candidate causes:** each with a status (usually Possible at this stage), the check that would settle it, and who can run it.
4. **Claims from others:** each with ✅ / ❌ / ⚠️ / ❔ and what would prove or refute it.
5. **Next steps in order**, with commands the user can run when you can't.
6. **Questions for the user**, only the ones that block progress.
7. **Queries for Infra**, if logs are needed (see kql-for-infra.md).

## Report template

Write the report in the user's language. Publish it where the user's team reads such things (a markdown file, a document, or a page from the agent's publishing tool, kept private until the user shares it).

```markdown
# <Short title: what failed, where, when>

## Summary
<Two to four sentences: what happened, the cause or causes with their status
(Confirmed / Most likely / Possible), and what has to happen next.>

## Causes
| # | Cause | Status | Evidence |
|---|---|---|---|
| 1 | <cause in one line> | Confirmed | E2, E5 |

<Per cause, a short paragraph: the mechanism, with code references as path:line at <commit>.>

## Checking the earlier analysis        (only when there was one)
| Claim | Verdict | Evidence |
|---|---|---|
| "<claim>" | ✅ / ❌ / ⚠️ / ❔ | <what the code or data shows, or the check that would settle it> |
<Which of its recommended fixes must not be applied, and why.>

## Fix steps
1. <step> — owner: <role or team> — <exact call or command, if any>
2. ...

## Risks and warnings
<For example: a bulk data fix that would pick inactive master rows; a timeout that makes
the popup unreliable; a hardcoded secret found in source (move to Key Vault and rotate).>

## Proposed code changes (not done)
<Each change, the file, and why. Marked as proposals.>

## Message for the reporter
> <Three to five plain sentences the user can paste to whoever reported the problem:
> what caused it, what they need to do, what the team is doing.>

## Evidence
### E1 — <what it proves>
Query / command (ran <UTC time>, ref <commit>):
<query>
Result (sanitized): <table, excerpt, or attached file>

## Not verified / limitations
<What you couldn't check and why; corrections to anything said earlier; extra load put on prod.>
```

## Security findings

Credentials in logs, hardcoded secrets, or access that shouldn't exist go to the user and the IT team, not into a report written for non-IT readers such as a study program's operations staff. In that report, say at most that an unrelated technical issue is being handled separately. Tell the user directly what was found, that the exposed secrets need rotating, and that an exposure in use is a security incident for IT Security under the BINUS incident response procedure.

## Writing tips

- Lead with the decision the reader must make. People forward the summary and the reporter message, not the evidence.
- Use counts, not adjectives: "58 of 148 theses in the period" instead of "many theses".
- Give times in WIB for people and UTC next to them for logs.
- When a number changed during the investigation, use the corrected one and say so under limitations.
