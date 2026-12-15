# Discovery questions

Pick only the questions the request and the material leave open. Ask the blocking ones with a proposed default ("Usulan saya: ..., setuju?"); record the rest as assumptions. Phrase them in the unit's language, not in technical terms.

## Finding the pain in an existing process

For requests like "simplify", "speed up" or "too complicated", the code shows where the process hurts before anyone describes it. Look for:

- **Steps and screens:** how many screens and actions one complete setup takes, and which values are typed by hand every time (per item, per stage, per period). Repetition that a copy or a default could remove is the usual target.
- **Work that has to be redone:** what a change to one thing resets elsewhere (editing a published item clears settings, a new version loses links).
- **Repair code:** maintenance functions, data-fix scripts and commented-out one-off fixes. Each one marks a place where the normal process failed often enough to need a tool.
- **History:** `git log --date=short --format='%ad %s' -- <paths>` for the area. Clusters of fixes and hotfixes on the deployed branch show the fragile parts.
- **Rules copied in several places** that have drifted apart.
- **Defaults that look like data** (fields pre-filled with today's date, placeholder values) and checks that exist only in the frontend.
- **Missing tests** around the rules the process depends on.

Then ask which of these hurts the users most. The problem you found in the code isn't necessarily the one they feel.

## Who

- Who uses this, by role, and roughly how many in each role? Who approves, who only views?
- Does access depend on the user's unit: study program, faculty, campus or location, academic career (undergraduate, graduate), online or on-site program?
- Can one person hold two roles at once (a lecturer who is also head of program)? Which role wins?
- Do people act on someone else's behalf (admin for a student, assistant for a lecturer)? Is that logged?

## When

- Is the process tied to an academic period or term? What happens to open items when the period closes or a new one opens?
- Are there deadlines? Who can extend them, and is the extension per person or for everyone?
- What are the peak moments (start of term, registration, grade publishing, defense season), and how many users act at the same time then?
- Does anything run on a schedule? What happens if a scheduled run fails or runs twice?

## What

- What are the statuses of the main record, and who moves it from one to the next? Can it go back?
- What are the limits: counts, amounts, credits (SKS), file types and sizes?
- What happens on rejection, cancellation, withdrawal, or a duplicate submission?
- Which values are free text and which come from master data? Who maintains the master data, and what happens to records that point at a master row that is later deactivated?
- Are there exceptions the unit handles manually today? Should the system support them or leave them manual?

## Data

- Where does each piece of data come from today, and which system is the source of truth?
- What personal data is involved (NIM, names, contact details, grades, health or financial information)? Does the feature need all of it?
- How long must the data be kept, and who may see history?
- Is there existing data to migrate? How much, how clean, and who decides how to fix bad rows?
- What must be reportable afterwards, by whom, and how often?

## Integration

- Which other systems send data in or receive data out? Real time, scheduled, or on demand?
- Who owns each of those systems, and is their contract (fields, formats, auth) documented?
- What happens when the other system is down or slow? Retry, queue, or tell the user?
- Do notifications go out (email, in-app, mobile push)? To whom, when, in which language?

## Quality

- What response time do users expect on the main screen and the main action?
- What may never be lost or duplicated (a submission, a grade, a payment)?
- Is there an audit requirement: who did what, when, and from where?
- Indonesian only, or Indonesian and English? Any accessibility needs?
- How will the unit test it in UAT, and who signs off?

## Change and release

- Does the change affect people who are mid-process when it goes live? How are their records handled?
- Can it be switched on per unit or per period (feature flag), or must it go live for everyone at once?
- Who needs to be told before release (help desk, units, other teams)?
