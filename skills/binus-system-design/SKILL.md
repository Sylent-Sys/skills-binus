---
name: binus-system-design
description: Produce a complete system design document for a BINUS IT system or feature, as a system analyst would hand it to developers. Works from a unit's request, existing documents and the existing code, and writes one Markdown document with Mermaid diagrams covering scope, as-is and to-be processes, use cases, numbered requirements with acceptance criteria, business rules, data model, API contracts, architecture on the team's Azure stack, security and privacy, observability, release and migration, test scenarios traced to requirements, design decisions with trade-offs, and open questions. Use this whenever the user asks for a system design, technical design, functional or technical specification, solution design, "desain sistem", "rancang fitur", "buatkan dokumen analisis", "analisis kebutuhan", "SRS", "FSD", "TSD", "BRD", "ERD", "arsitektur untuk fitur ini", or wants a new feature or system planned before coding, even if they only paste a request from a unit and ask "ini bagaimana desainnya?".
compatibility: Writes Markdown with Mermaid diagrams. Reads the existing repos when the design touches a current system. PowerShell 7 (pwsh) for the bundled document checker; mermaid-cli (mmdc) optional for rendering diagrams. Works with the superpowers and antislop skills when they are installed, without needing them.
metadata:
  owner: BINUS IT
  version: "1.1"
---

# System design for BINUS IT

A design document exists so that developers build the right thing once, reviewers can see the risky choices before they are made, and the unit that asked can confirm the behaviour in its own words. The expensive failures are quiet: a rule nobody asked about (what happens to a request when the academic period closes?), a data model that can't answer the query the main screen needs, a migration with no way back, an integration that breaks when it is retried. This skill spends its effort on surfacing those early, tying every requirement to a design element and a test, and stating each decision with the option it rejected.

Files in this skill:
- [assets/design-doc-template.md](assets/design-doc-template.md): the document to fill in. Copy it; don't write the structure from memory.
- [references/discovery-questions.md](references/discovery-questions.md): questions that uncover missing rules, by topic.
- [references/stack-patterns.md](references/stack-patterns.md): how designs fit the team's stack (React, .NET on Azure Functions or App Service, Cosmos DB or SQL Server, Redis, Event Grid, Application Insights, Azure DevOps), with known pitfalls.
- [references/mermaid-guide.md](references/mermaid-guide.md): diagram patterns that render on GitHub and Azure DevOps.
- [references/review-checklist.md](references/review-checklist.md): the self-review before handing over.
- `scripts/Test-DesignDoc.ps1`: checks sections, traceability, Mermaid blocks and leftovers.

## Ground rules

- **Don't invent facts about BINUS.** Unit names, policies, academic rules, existing system behaviour and volumes come from the user, their documents or the code. Anything else is an assumption with an ID (A-01) that someone must confirm, or an open question (Q-01).
- **Existing code wins over memory.** When the feature lives in a current system, read the repo at the branch that is deployed and cite `path:line`. Follow the patterns already there (naming, layering, auth, data access) unless the document argues for changing them.
- **Personal data is designed, not added later.** Student and staff data falls under Indonesia's Personal Data Protection Law (UU No. 27/2022). Collect only what the feature needs, say who can see it, how long it is kept, and how access is logged.
- **No secrets in the document.** Name settings and Key Vault secrets; never write their values.
- **Security weaknesses found while reading code** (credentials in source, anonymous endpoints, disabled authorization checks) go to the user straight away, apart from the design, with advice to rotate what is exposed and to involve IT Security under the BINUS incident procedure. The document mentions them only where the design depends on them, never with values.
- **Ask before committing or publishing** the document, and before creating work items from it.

## Working with other skills

These are optional. When they are installed (their names may carry a prefix, such as `superpowers:brainstorming`), use them for the parts below; when they aren't, the steps in this skill are complete on their own, and don't install them yourself. Companion skills add method, not permission: where one says something different, this skill's ground rules, steps and document format win, because they carry team rules the companion doesn't know.

| Skill | Use it for | But |
|---|---|---|
| brainstorming (superpowers) | The discovery dialogue in step 3: one question at a time, options with a recommendation | When the user wants the draft first, its own opt-out applies and step 3's fallback takes over. Its approaches become D-xx decisions, and its review is the checklist in step 7. The result is one document in this skill's template, saved as step 8 says: no separate spec, no commit, and no implementation plan unless the user asks |
| writing-plans (superpowers) | Turning an approved design into an implementation plan | Only after the user approves the design and asks to move on |
| antislop-copywriting, with the antislop core | A prose pass over the document before step 7 | Keep IDs, tables, headings, acceptance criteria and the document's language as they are |
| antislop-ui, antislop-human | The UI section: screen states, accessibility | The document describes screens; it doesn't contain UI code |

The antislop core is written for building interfaces: it may ask which mode to use, which ends the turn, and it runs a delivery gate that expects a running app. For a document, don't stop to ask; apply its writing rules, and report the gate items that apply in your reply rather than in the document.

## Step 1: Size the job

Decide the mode with the user's request and say which one you chose:

- **Full:** a new system, a new module, anything with new data stores or integrations, or a change to how a whole group of users does its job (a workflow redesigned, steps removed, screens replaced). Fill every section of the template.
- **Light:** a contained change to an existing feature (a new field, a rule change, a new endpoint). Fill the sections the template marks as required for light mode; mark others "Tidak berlaku" with a one-line reason.

## Step 2: Gather the material

- **The request:** quote the unit's words in the document's background section. Note who asked, the deadline if any, and what triggered it.
- **Existing documents:** read them; note what they decide and where they conflict with the request.
- **Existing code** (when the feature touches a current system): map the as-is before designing. Find the entities and their fields, the endpoints and who calls them, the statuses and their transitions, scheduled jobs, integrations, and configuration. Read at the deployed branch (`git show origin/<branch>:<path>`, `git grep -n <symbol> origin/<branch> -- <dir>`). Write down what you verified and what you inferred.
- **Branches:** when development starts from a different branch than the deployed one (for example `uat` and `prod`), compare them for the paths involved, in both directions (`git log --oneline origin/<dev>..origin/<deployed> -- <paths>`). Fixes on the deployed branch that the development branch lacks become a prerequisite in the release section; changes only on the development branch are not yet the as-is.

## Step 3: Discover what's missing

Requests describe the happy path. Go through [references/discovery-questions.md](references/discovery-questions.md) and pick the questions this request leaves open. When the request names a pain rather than a behaviour ("sederhanakan", "percepat", "terlalu ribet"), first find where the pain is in the existing process (the same file has a section for that) and confirm with the user which part hurts most; the design follows from that answer. Then:

- Ask the user the questions that block the design, at most about seven at a time, grouped by topic, each with your proposed default so they can answer "ya" quickly. When you can't ask (the user wants the draft first), put them in the open-questions table with the default in its own column and design on the default.
- Turn the rest into assumptions (A-xx) with the default you will design for, and keep designing. Don't stall the document on answers that only change details.

## Step 4: Write the requirements

Use IDs so everything can be traced:

- **Actors and roles** with what each may see and do.
- **Functional requirements** `FR-01…`: one behaviour each, from the user's view, with acceptance criteria in Given/When/Then. Include the unhappy paths: rejection, cancellation, timeout, duplicate submission, period closing.
- **Business rules** `BR-01…`: rules that hold regardless of screen (eligibility, limits, deadlines, approvals), each with its source (who said it, or which document or code).
- **Non-functional requirements** `NFR-01…`: measurable targets. Peak load around academic events (registration, grade publishing, defense scheduling) matters more than averages. Cover performance, availability, security, privacy, audit, accessibility and language (Indonesian/English).

## Step 5: Design

Fill the design sections of the template. The diagrams come from [references/mermaid-guide.md](references/mermaid-guide.md); the technology choices from [references/stack-patterns.md](references/stack-patterns.md).

- **Architecture:** context diagram (who and what talks to the system) and container diagram (frontend, APIs, functions, stores, queues, external systems).
- **Processes:** as-is and to-be flows for the main use cases, and a sequence diagram for each interaction that crosses components, including the failure path.
- **Data:** ERD, plus for each store the access patterns it must serve. For Cosmos DB, choose the partition key from the access patterns and show the document shape; for SQL, the tables, keys and indexes. Every status field gets a state diagram.
- **APIs and events:** each endpoint with method, route, auth, request and response examples, errors, and idempotency; each event with its schema, producer, consumers and retry behaviour.
- **Security, observability, configuration, release and migration:** as the template asks. Every data migration has a dry-run, a backup, a verification and a rollback.
- **Tests:** scenarios mapped to each FR and BR, plus UAT scenarios the unit can run in its own words.

Keep the design as simple as the requirements allow. Every component you add is one more thing to deploy, monitor and explain.

Let depth follow certainty. Where a section hangs on an unanswered blocking question, write the shape and the dependency ("ditentukan oleh Q-02") rather than detailed payloads, numbers or screens that the answer may throw away. With several blocking questions open, deliver that draft early and refine it once they're answered.

## Step 6: Record decisions

For each real choice (sync vs async, Cosmos vs SQL, new service vs extend existing, polling vs events), write a decision `D-01…`: context, options considered, choice, why, and the consequences the team accepts. A decision with only one option considered isn't a decision; either add the alternative or drop the entry.

## Step 7: Review and check

Go through [references/review-checklist.md](references/review-checklist.md), then run the checker and fix what it reports:

```powershell
pwsh -NoProfile -File <skill-dir>/scripts/Test-DesignDoc.ps1 -Path <document.md> -Mode Full   # or Light
```

Add `-Render` when mermaid-cli (`mmdc`) is installed: it renders every diagram locally and reports Mermaid's parse error with the document line. Without it, only structural mistakes in diagrams are caught, so say in the delivery that the diagrams weren't rendered.

It fails on missing required sections, FRs without a test row or without a mention where they are realised, IDs defined twice or never defined, unbalanced Mermaid blocks, and template placeholders left behind. It warns on BRs that nothing enforces or tests and NFRs without a verification method. A pass means the structure holds, not that the design is right; the checklist is what catches inactive approvers, unstated caches and test shortcuts that could reach prod.

## Step 8: Deliver

Save the document where the user wants it. Default: `docs/design/<yyyy-mm>-<feature-slug>.md` in the repo of the main system involved, or under the current folder (still in `docs/design/`) when there is no repo. The Markdown file is the deliverable even when other document or publishing tools are available; convert, upload or publish it only when the user asks. Then reply in the user's language with:

1. The path, the mode, and a three-line summary of the design.
2. The blocking open questions (Q-xx) and the assumptions (A-xx) that most change the design if wrong.
3. The decisions (D-xx) worth a reviewer's attention.
4. What you did not verify (for example, volumes you estimated or code you couldn't read), also listed in the document's assumptions section.
5. Security weaknesses you came across, if any, as the ground rules describe.

Publishing to an Azure DevOps wiki needs one change: wiki pages use `::: mermaid` blocks instead of fenced `mermaid` code blocks (see the Mermaid guide).
