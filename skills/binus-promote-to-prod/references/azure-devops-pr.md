# Azure DevOps PRs from this machine

Organization: `https://dev.azure.com/itbinus`. The project and repo names usually match the folder name, for example project `SSG3-C1-AcademicServices` and repo `SSG3-C1-AcademicServices`. Check with `git remote -v`.

## Pick the tool

1. **`az` CLI** (installed through scoop). It needs the `azure-devops` extension (`az extension show --name azure-devops`) and the user's login (`az account show`). If the user isn't logged in, ask them to run `az login` themselves. Never sign in for them.
2. **Web UI** in the built-in browser, when `az` isn't usable. The user signs in themselves. Fill in the title and description from the template below.

Don't read tokens out of Git Credential Manager to call the REST API yourself, and never print a token.

## Common commands

```powershell
$org = 'https://dev.azure.com/itbinus'

# Is there already an active PR from the personal prod branch to prod?
az repos pr list --org $org --project <project> --repository <repo> `
  --source-branch <prod-branch> --target-branch prod --status active -o table

# Repo id, needed for az rest
az repos show --org $org --project <project> --repository <repo> --query id -o tsv

# Create with a title only (see the description caveat below)
az repos pr create --org $org --project <project> --repository <repo> `
  --source-branch <prod-branch> --target-branch prod --title "feat: ..." -o json

# Abandon a PR that should not exist (e.g. a second prod PR opened by mistake)
az repos pr update --org $org --id <id> --status abandoned
```

### Setting the description (and the title, when it changes)

`az repos pr create --description` and `az repos pr update --description` go through `az.cmd`, which keeps only the first line and strips quotes. `az devops invoke` with PATCH on pullRequests fails. Use `az rest` with a JSON body file instead:

```powershell
# body.json, UTF-8 without BOM (the PowerShell 7 default): {"title": "...", "description": "..."}
az rest --method patch `
  --resource 499b84ac-1321-427f-aa17-267ca6975798 `
  --uri "$org/<project>/_apis/git/repositories/<repoId>/pullrequests/<id>?api-version=7.1" `
  --headers "Content-Type=application/json" `
  --body "@body.json"
```

`499b84ac-1321-427f-aa17-267ca6975798` is Azure DevOps' own resource id, the same for every organization. Keep `body.json` in a temporary folder and delete it afterwards.

### Completing a dev or UAT PR (never a prod PR)

Do this only when the user asked for it ("merged ke dev"). Completing needs the PR's current source commit:

```json
{
  "status": "completed",
  "lastMergeSourceCommit": { "commitId": "<lastMergeSourceCommit.commitId from GET>" },
  "completionOptions": { "mergeStrategy": "noFastForward", "deleteSourceBranch": false }
}
```

Send it with the same `az rest --method patch` call. After completing, run `git fetch` and confirm with `git branch -r --contains <sha>`.

## Limits and gotchas

- **Description: 4000 characters at most.** Longer bodies fail with `InvalidArgumentValueException`, so measure before sending: `(Get-Content body.json -Raw | ConvertFrom-Json).description.Length`.
- **Titles: ASCII only.** `az` prints cp1252 on Windows, so you can't confirm that a character like "⇄" was saved correctly.
- **Reviewers:** branch policy adds them. Don't add them by hand.
- **One active PR per source/target pair.** If one is active, add commits to that branch and update its text. Don't open a second one.

## Description template (English)

```markdown
## Summary
<What goes to prod and why, in 2-3 sentences. Source PRs: dev/UAT !<n>, !<n>.>

## Commits
| Prod commit | Source commit | Source PR | Subject |
|---|---|---|---|
| <sha> | <sha> | !<n> | <subject> |

## Conflict resolution
<"None", or what was adapted for prod and why, e.g. dev-only flag left out.>

## Impact / needs confirmation
<Changes prod users will notice beyond the feature, new App Settings, data migrations. "None found" if the scan found nothing.>

## Testing
<What was built or tested on the prod branch, the baseline compared against, and what was not verified.>

## Deploy
<Deploy order (backend before frontend), settings to add, checks after deploy. Related PR: <link>.>
```

When adding commits to an existing PR, extend each section instead of replacing it, and update the title so it names every feature in the PR.

### Finding the source PR of a commit

Azure DevOps writes the PR number into the merge commit, as `Merged PR <n>: <title>` or `Merge pull request <n> from <branch> into <target>`. The first such merge on the commit's way into the source branch is its PR:

```powershell
git log --ancestry-path --reverse -E --grep='^Merged? (PR|pull request) [0-9]+' --format='%h %s' <sha>..origin/<source> | Select-Object -First 1
```

A squash-merged PR has no merge commit; the commit on the source then carries `Merged PR <n>` in its own subject. Check that the PR title fits the commit, and write "unknown" in the table rather than guess.
