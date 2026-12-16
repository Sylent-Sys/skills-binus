---
name: binus-prod-incident
description: Investigate a problem in a BINUS production or UAT system and find its root cause with evidence, without changing anything in prod. Traces the request through every layer of the code that is actually deployed, checks prod data with narrow read-only queries, verifies other people's or another AI's root-cause claims one by one, writes KQL queries for the Infra team when the logs are out of reach, and produces a report with numbered evidence and no personal data. Use this whenever the user reports something failing or wrong in prod or UAT, such as an error popup, a failed upload or publish, 401, 403 or 500 responses, intermittent failures, or data that looks wrong, or says things like "cek kenapa gagal", "investigasi error ini", "tolong analisis bug di prod", "kenapa datanya begini", "ini analisis AI lain, benar tidak?", "buatkan query KQL untuk tim Infra", "cek log App Insights", or shares a HAR file, screenshot or error message from a live system, even if they never say "incident".
compatibility: Needs git and read access to the repos involved. Prod data access, if any, should be read-only. PowerShell 7 (pwsh) for the bundled evidence script. Works with the superpowers and antislop skills when they are installed, without needing them.
metadata:
  owner: BINUS IT
  version: "1.2"
---

# Investigating a production incident

The goal is a root cause that someone else can check, not a plausible story. Incidents in these systems rarely sit where the symptom shows: a field is renamed by a hook nobody read, a key is cached per instance so only some requests fail, a value was stored in the wrong shape months earlier, or an error popup fires on a timeout while the work actually succeeded. So this skill puts its effort into following the real code path, proving each claim with evidence the reader can rerun, and saying plainly how sure each conclusion is.

Read [references/evidence-and-report.md](references/evidence-and-report.md) before writing the report, and [references/kql-for-infra.md](references/kql-for-infra.md) when logs are needed. Use `scripts/Protect-Evidence.ps1` on every file you attach.

## Ground rules

- **Prod is read-only.** Never write, delete or "quickly fix" prod data or settings during an investigation, even when a connection string or endpoint that could do it is at hand. A fix is a separate, approved step that someone with prod access runs. UAT writes only where the user has said they are allowed.
- **Secrets stay out of the conversation.** Read keys inside scripts from local settings, environment variables or Key Vault, and never print them. When you list settings, filter by exact name, since a loose filter such as "db" also matches other keys. If the user pastes a key or connection string into the chat, don't repeat it, and advise rotating it.
- **Narrow queries only.** Filter by partition key, IDs, period or unit, and select only the fields you need. A broad query on prod costs real capacity and can hit rate limits (Cosmos DB answers with 429). If that happens, stop and narrow, don't retry the same query.
- **Personal data doesn't leave the investigation.** Student and lecturer names, NIM, emails, phone numbers, thesis titles, meeting links and passcodes are removed from everything you report or attach.
- **Security incidents change the job.** If you find signs of a breach, leaked credentials in use, or data exposed to people who shouldn't see it, stop probing. Tell the user to follow the BINUS incident response procedure with IT Security, and help them with that. Hardcoded passwords or keys found in source, or secrets found in logs, are reported to the user and the IT team with a recommendation to move them to Key Vault and rotate them; keep them out of reports meant for non-IT readers.

## Working with other skills

These are optional. When they are installed (their names may carry a prefix, such as `superpowers:systematic-debugging`), use them for the parts below; when they aren't, the steps in this skill are complete on their own, and don't install them yourself. Companion skills add method, not permission: where one says something different, this skill's ground rules win, because they carry team rules the companion doesn't know.

| Skill | Use it for | But |
|---|---|---|
| systematic-debugging (superpowers) | Its discipline in steps 2 to 6: root cause before any fix, one hypothesis at a time | Its fix and test phases don't apply here. Prod stays read-only and this skill ends with a report (see "What this skill doesn't do") |
| verification-before-completion (superpowers) | Before calling a cause Confirmed or the report complete | The evidence is the numbered E1…En items, rerunnable by the reader |
| antislop-copywriting, with the antislop core | The prose of the report and of the message for the reporter | Keep statuses, evidence numbers and verdict marks. It doesn't replace running Protect-Evidence |

The antislop core is written for building interfaces: it may ask which mode to use, which ends the turn, and it runs a delivery gate that expects a running app. For a report, don't stop to ask; apply its writing rules only.

## Step 1: Frame the incident

Write down, before investigating:

- **Symptom:** the exact message, status code or wrong value, and where it appears (page, endpoint, job).
- **When:** each occurrence in WIB and UTC (WIB is UTC+7). Log queries need UTC; people report in WIB.
- **Scope:** which units, programs, periods, users or records are affected, and which comparable ones are fine. The contrast is often the strongest clue.
- **What is already known:** screenshots, HAR files, upload result files, and anyone's earlier analysis. Treat earlier analyses, including another AI's, as claims to check, not facts.
- **What access you have:** repos, prod data (read-only?), logs. Name what you can't see, because that decides whether you need the Infra team (step 5).

Ask only for what you can't find yourself, such as the time of a failure or a missing file.

## Step 2: Follow the code that is actually deployed

Read the code at the deployed ref, not the working branch: `git fetch`, then `git show origin/<prod-branch>:<path>`, `git grep -n <symbol> origin/<prod-branch> -- <dir>`. Prod branches are named differently between repos (`prod`, `Production`, `main`), so check `git branch -r` and ask if unsure. Note the commit you read, because the report cites it.

Trace the request end to end, across repos when it crosses them: frontend → relay or gateway → API → middleware, hooks and filters → service → data store or queue → consumer. The layers people skip are the ones that change the data on the way: attribute-based hooks (`[Before...]`, action filters), middleware, DI registrations that swap implementations, mapping profiles, and code that reads configuration once at startup. When a token, key or URL is involved, find the code that issues it, not only the code that checks it; they often live in different repos.

Cite every claim about code as `path:line` at the commit you read.

## Step 3: Check the data

Query prod read-only, narrowed to the affected scope, and save each query with its raw output as an evidence file in a working folder (not in the repo). Then:

- **Compare affected with unaffected records.** What differs: status, a field's shape (a name stored where a GUID belongs), a missing related record, an inactive master row with the same name as an active one.
- **Measure the scope** with counts: "58 of 148", "967 of 967". A count turns "some records" into a decision about a bulk fix.
- **Find the origin** of bad data: which code path wrote it, and when (created and modified timestamps, audit logs). If you can't prove the origin, say so.

## Step 4: Reproduce offline

When the failing logic is a validation, mapping or calculation, rerun it offline against the saved data: copy the relevant function into a small script, or call it from a test project, without touching prod. A reproduction that yields exactly the statuses the user saw is the strongest evidence you can get. Use the same harness to dry-run a proposed fix and count what it would change, including records it would get wrong.

## Step 5: Logs you can't reach

If the answer lies in Application Insights or other logs you can't access, write the queries for the Infra team following [references/kql-for-infra.md](references/kql-for-infra.md): exact UTC windows, mandatory queries first, and a guide that maps each possible result to a cause. Ask Infra to confirm whether settings exist and which host they point to, never to send their values.

## Step 6: Decide, and say how sure you are

Give each candidate cause one status:

| Status | Meaning |
|---|---|
| Confirmed | Reproduced, or shown directly by the evidence |
| Most likely | Fits all the evidence; one named check would settle it |
| Possible | Not ruled out, but less evidence |
| Ruled out | Contradicted by evidence, cited |

For every cause that isn't confirmed, name the evidence that would settle it and who can get it. When checking someone else's analysis, go claim by claim with ✅ correct, ❌ wrong, ⚠️ partly right, or ❔ not yet proven (no evidence either way, which is the usual state when a claim arrives before you have checked anything), each with its evidence or the check that would settle it, and say which of their recommended fixes should not be applied and why. Recommending a fix for a cause that isn't there is a real risk, because it can break a contract that was correct.

Intermittent failures deserve a specific question: what differs between requests that pass and requests that fail? The usual answer is per-instance state, such as configuration read at startup, an in-memory cache, or a key that one instance hasn't reloaded.

## Step 7: Report

Early on, before you have repo or data access, the useful answer is an interim one: the framing, candidate causes with their status, the checks that would settle each one and who runs them, and any queries for Infra. Use the interim format in the reference file, and don't hold it back waiting for the full report.

For the final report, follow the template in [references/evidence-and-report.md](references/evidence-and-report.md): summary per cause, numbered evidence E1…En with the exact query or command and sanitized output, the fix steps in order with who does each, risks (for example, why a bulk data fix must not run yet), proposed code changes marked as not done, a short message the user can send to whoever reported the problem, and what you could not verify.

Before attaching anything, run `scripts/Protect-Evidence.ps1` on the evidence files and read its scan output. Leave out screenshots and original spreadsheets that contain personal data unless the user asks for them.

Reply in the user's language, usually Indonesian. If you corrected something you said earlier, say so explicitly in the report.

## What this skill doesn't do

It doesn't apply fixes. Code fixes go through the normal dev → prod flow, and data fixes run as a separate, approved step: dry-run, backup, approval, run, then verification. When the user wants to move on to the fix, finish the report first so the fix has evidence to point at.
