# Generalising and cleaning a draft

A team skill is read by every colleague's agent and by anyone on GitHub. A line belongs in it only if you would be comfortable seeing it on a public web page, and if it helps an agent working for someone other than the user. Everything else goes to one of the other places below.

## Where each detail goes

| Found in history | In a team skill | Example in the skill |
|---|---|---|
| Secret: password, key, token, connection string, function key in a URL | Nowhere. Tell the user once if it was printed or pasted, and advise rotating it | "List names only: `--query \"[].name\"`. A plain list prints every value into the transcript." |
| Per-person value: name, branch, git identity, folder, account | The personal settings section: what the value is, how to find it, confirm once | `prod-<nama>`, found with `git branch -r --list 'origin/*<nama>*'` |
| Internal host, resource name, resource group, vault, database, subscription or tenant ID, IP address | Out. Say how to find it (repo config, an `az` query, the user's notes) or use a placeholder | `<prod-app>`, `<resource-group>`, "the vault named in the app's Key Vault reference" |
| Security detail: anonymous endpoint, master key, way around a login, disabled check, known weakness | Out entirely. Tell the user; real weaknesses go to IT Security under the BINUS incident procedure | A general rule at most: "never put keys in URLs or command lines" |
| Personal data: names, NIM, staff numbers, emails, phone numbers, grades, thesis titles | Out. Examples use clearly fake data | `Budi Contoh`, `<nim>`, `nama@example.com` |
| A colleague's or a unit's name | A role | "the Infra team", "the reviewer", "the unit that asked" |
| Repo-specific facts the workflow needs (branch names, build commands) that aren't sensitive | A reference file per repo or system, like `references/repos.md` in binus-promote-to-prod | A table of repos with their branches and build commands |
| Repo-specific facts that are sensitive or only matter to the user | The user's own memory or instruction file | Nothing in the skill |
| A rule seen once (one app, one session) | A condition the next agent can observe, or a question to ask | "When the prod app has a deployment slot, compare the slot too" |
| A command that worked | The command with placeholders, and why it is written that way | `az functionapp config appsettings list -n <app> -g <rg> --query "[].name" -o tsv` |
| A command you changed or added | Only after it ran in the replay test, or marked as unverified for the reviewer | |
| The story of a session | The rule it taught, with its reason | See below |

## From story to rule

A skill states what to do and why. It doesn't tell what happened, because the next agent's case has different dates, apps and people, and a story invites it to match the wrong details.

| Story (leave out) | Rule (write) |
|---|---|
| "On 3 September the agent printed a connection string and the user stopped it." | "List setting names only. A plain list prints every value, including connection strings, into the transcript." |
| "In one check a key was missing from the staging slot, and an earlier release had failed for that reason." | "When the prod app has a deployment slot, compare the slot's settings too. Settings marked as slot settings stay with the slot, so a release that misses them fails after the swap." |
| "Dina said ThesisReminder__Enabled is UAT-only." | "A key that only UAT has is not proposed for prod until the user confirms it isn't UAT-only on purpose. Remember the confirmed UAT-only names in the user's memory for the next release." |

The reason is what lets an agent judge a case the skill doesn't list. When the history gives a rule without a reason, ask the user for it rather than invent one.

## What to show the user

Before anything is committed, list what you took out by kind and count, without values:

```text
Dikeluarkan dari draf:
- 2 nilai rahasia (connection string, account key): tercetak di sesi lama, sebaiknya dirotasi
- 4 nama resource Azure dan 1 ID subscription: diganti placeholder dan cara menemukannya
- 1 detail keamanan (auth anonymous di UAT): tidak masuk skill, sudah saya sampaikan terpisah
- data uji 1 mahasiswa: diganti contoh palsu
Digeneralisasi dari satu kasus (mohon konfirmasi):
- cek slot deployment, hanya terlihat di satu aplikasi
```

The user knows which of their systems are sensitive better than any pattern does, and the list lets them catch what the scan missed.
