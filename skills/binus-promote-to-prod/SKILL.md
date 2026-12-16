---
name: binus-promote-to-prod
description: Promote changes in a BINUS IT repo on Azure DevOps (dev.azure.com/itbinus) from the dev or UAT branch to prod. Picks the right commits, cherry-picks them onto the developer's personal prod branch (such as prod-budi) in the prod worktree, checks the build and the impact on prod users, then opens or updates the single PR to prod without ever completing it. Also answers "is this commit or feature already in prod?" by comparing branches without checking anything out. Use this whenever the user says things like "bawa ke prod", "siapkan di workdir prod", "buat PR ke prod", "cherry-pick ke branch prod saya", "commit, push ke dev, merged ke dev, lalu PR ke prod", "sudah masuk prod belum?", "fitur ini ada di prod?", "bawa perubahan UAT ke prod", or asks to release, promote or ship a dev or UAT change to production in a BINUS repo, even if they never say "promote".
compatibility: Needs git and PowerShell 7 (pwsh) for the bundled script; the az CLI with the azure-devops extension, or the Azure DevOps web UI, for PRs. Works with the superpowers and antislop skills when they are installed, without needing them.
metadata:
  owner: BINUS IT
  version: "1.3"
---

# BINUS dev/UAT → prod promotion

Prod in these repos never gets a straight merge of dev or UAT. It gets a hand-picked subset, carried by a personal prod branch and one PR that reviewers approve and merge. The common failures are expensive and quiet: a commit that depends on dev-only code breaks the prod build, an unrelated change rides along, or a removed guard changes what real students see. This skill therefore spends its care on choosing commits and checking their effect, and it leaves approval and merging of the prod PR to the reviewers.

Before you start on a repo, read [references/repos.md](references/repos.md) for its branch names, worktree path, build commands and known gotchas. Read [references/azure-devops-pr.md](references/azure-devops-pr.md) before you create, update or complete a PR.

## Personal settings

Several developers use this skill, so the per-person values are not written in it. You need four of them:

| Setting | Example | Used for |
|---|---|---|
| Name in personal branches | `budi`, giving `dev-budi`, `prod-budi` | The branch names in repos.md, where `<nama>` stands for it |
| Git author names | `Budi Santoso, budis` | The script's `-Author` filter |
| Work git identity | `Budi Santoso <budi.santoso@...>` | The committer of cherry-picks |
| Checkout folder | `C:\Users\<user>\Documents\Project` | Finding repos and placing the prod worktree |

Look for them first in what you already know about this user: your memory, and the user's or the repo's instruction files (`CLAUDE.md`, `AGENTS.md`, and the like). Otherwise infer them and have the user confirm once:

- **Branches:** `git branch -r --list 'origin/*<nama>*'`. Names vary between repos and people (`prod-<nama>`, `prod-<nama>-universal`), and some people also keep feature branches (`prod-<nama>-<fitur>`), so take them from the remote, not from the pattern.
- **Author names:** `git log origin/<source> --format='%an <%ae>' | Sort-Object -Unique`, then keep every name that shares the user's e-mail addresses. One person often commits under several names (`Budi Santoso`, `budis`, a personal account). The script matches names case-insensitively.
- **Work identity:** `git config user.name` and `git config user.email` in the repo show what new commits would use; the user's recent commits on the remote show what they should be.

Once confirmed, suggest the user save them in their own agent instructions or memory, not in this skill, which is shared and gets overwritten on update.

## Ground rules

- **Never complete the prod PR and never push to `prod` itself.** Branch policy adds the reviewers. Merging is their call.
- **Ask before every push and before creating or updating a PR**, unless the user's request already says to do it ("push ke dev, buat PR ke prod" counts). Say what goes to which branch.
- **No `--no-verify`, no plain `--force`.** If a hook fails, fix its cause. The only force push is `--force-with-lease` on the personal prod branch in the reset case in step 3. A request to push ("push ke branch prod saya") doesn't cover it: ask for it separately, naming the commit it overwrites.
- **Commit as the work identity.** The global git identity on this machine may be a personal one. Cherry-picks keep the original author but take the committer from config, so check `git config user.name` and `git config user.email` in the repo against the user's earlier commits on the remote. If they differ, ask to set them per repo; until the user agrees, pass the identity per command (`git -c user.name="..." -c user.email="..." cherry-pick ...`) rather than writing config.
- **Leave the main checkout alone.** It usually sits on the personal dev or UAT branch with uncommitted work. Do the prod work in a separate worktree.
- **Keep secrets out of it.** Don't print tokens or keys, and don't pull tokens out of the credential manager to call APIs. Use the user's own `az` login or the Azure DevOps web UI.

## Working with other skills

These are optional. When they are installed (their names may carry a prefix, such as `superpowers:using-git-worktrees`), use them for the parts below; when they aren't, the steps in this skill are complete on their own, and don't install them yourself. Companion skills add method, not permission: where one says something different, this skill's ground rules win, because they carry team rules the companion doesn't know.

| Skill | Use it for | But |
|---|---|---|
| using-git-worktrees (superpowers) | Its safety checks before creating the prod worktree in step 3 | Create the worktree with plain `git worktree add` at the path in step 3, not in `.worktrees/` and not with the agent's own worktree feature, which works on the session's folder rather than this repo |
| verification-before-completion (superpowers) | Before saying the branch or PR is ready (step 6) | Run the baseline on `origin/prod` first; only new failures count |
| finishing-a-development-branch (superpowers) | Not used in this flow | Its merge and PR options conflict with it: the prod PR is never completed, and every push needs the user's go-ahead |
| antislop-copywriting, with the antislop core | The PR title and description | English, ASCII title, under 4000 characters, the template in azure-devops-pr.md |

The antislop core is written for building interfaces: it may ask which mode to use, which ends the turn, and it runs a delivery gate that expects a running app. For a PR description, don't stop to ask; apply its writing rules only.

## Step 0: Pin down the request

Work out four things, and ask only about what the request and the repo can't tell you:

1. **Repos.** A feature often spans a frontend and a backend repo, and each one gets its own PR.
2. **Source.** This is `dev` or `uat`, depending on the repo (see repos.md).
3. **What to promote.** This can be commit SHAs, dev or UAT PR numbers, a feature name, or "my commits since X". When you had to search for the commits, show the list and get a yes before cherry-picking.
4. **How far to go.** The options are check only, prepare the branch, push, or open the PR. "commit, push ke dev, merged ke dev, siapkan juga di workdir prod, kemudian buat PR ke prod" means the whole chain, from step 2 to step 7.

## Step 1: Check only ("sudah masuk prod belum?")

Fetch the branches you compare, then run the bundled read-only script:

```powershell
git -C <repo> fetch origin <source> prod <personal prod branches>
pwsh -NoProfile -File <skill-dir>/scripts/Find-PendingCommits.ps1 -Repo <repo> -Source origin/<source> -Target origin/prod -Author '<author names>' -Waiting 'origin/prod-<nama>*' -HideInProd
```

`<source>` is `dev` or `uat`, per repos.md. Narrow the run with `-Since <date>`, `-Commit '<sha>,<sha>'` or `-Path <dir>`. Lists go in one quoted, comma-separated string, because `pwsh -File` doesn't take PowerShell arrays. On a large repo the script takes up to a minute. Its header says when the repo last fetched, from any branch. If that is old, or you didn't fetch these branches, fetch before you trust the answer.

| Status | Meaning | What to do |
|---|---|---|
| `InProd` | The same patch is in prod | Nothing |
| `PickedX` | A prod commit says "cherry picked from commit <sha>" | Treat it as promoted |
| `SubjectMatch` | A prod commit has the same subject but a different patch | Probably promoted with adjusted context. Confirm with `git range-diff <src>^! <prod>^!` |
| `ContentInProd` | No matching commit, but its current lines are all in prod's copy of the same files | Treat it as promoted, usually by a squash merge or a pick without `-x`. Read the diff before relying on this for a commit you are about to promote |
| `Superseded` | Later source commits replaced or reverted all of it | Nothing to promote on its own. A later commit that builds on it may need it for context |
| `IgnoredOnly` | It touches only `-IgnorePath` folders | Nothing |
| `Missing` | None of the above | Not promoted. `Content` says how much of it prod already has: near 100% means prod later changed some of the same lines, so compare before promoting. Blank means only whitespace, brackets, binary or very large files changed |

`git cherry` and `--cherry-mark` match whole patches. They miss work that reached prod through a squash merge, a pick without `-x`, or a pick whose context lines differ (DI registrations in `Startup.cs`, for example). Where the source and prod diverged months ago, a patch-only comparison can report hundreds of promoted commits as missing; the content check brings that down to the few that matter. It compares lines, not their order, so treat it as strong evidence rather than proof. When the source carries folders that never go to prod, such as agent plan folders or sample data, pass them with `-IgnorePath '<dir>,<dir>'`.

`-Waiting` covers the user's personal prod branches. The header shows how far each one is ahead of and behind prod, and `WaitingIn` names the branch that already carries a commit. A branch that is 0 commits ahead of prod carries nothing pending, whatever PR it belongs to. Whether a branch has an active PR needs `az` or the web UI (azure-devops-pr.md); if you can't check, say so rather than guess.

To check a feature rather than commits, read straight from the ref and never check out: `git show origin/prod:<path>`, `git ls-tree -r --name-only origin/prod -- <dir>`, `git grep -n <symbol> origin/prod -- <path>`.

Answer with a table of the rows that need attention, one line counting the rest (`InProd 71, ContentInProd 127, ...`), and which rows you would not promote and why (UAT-only, reverted). If checking was all the user asked for, stop here.

## Step 2: Dev/UAT stage (only when asked)

- **One feature per commit.** Each commit has to be cherry-pickable to prod on its own, so don't bundle unrelated changes even when they were made together.
- **Commit messages from PowerShell:** write the message to a file and use `git commit -F <file>`. Piping a here-string to `-F -` commits nothing.
- **Push the personal dev branch and open the PR to `dev` or `uat`.** Complete it only when the user asked ("merged ke dev"), with a no-fast-forward merge and the source branch kept. Before creating or completing it, check `git branch -r --contains <sha>`, because the user sometimes merges it themselves first.

## Step 3: Prepare the personal prod branch

1. **Use the prod worktree.** Find it with `git worktree list`; repos.md names the usual one. If there is none, create it with plain git, next to the repo rather than in the scratchpad, because deep paths fail with "Filename too long" there: `git -c core.longpaths=true worktree add <repo>-prod <prod-branch>`. The C: drive is often nearly full, so check free space first, since a build needs hundreds of MB.
2. **Make sure the worktree is clean:** `git status --porcelain` must print nothing.
3. **Check for an active PR from the personal prod branch to `prod`** (see azure-devops-pr.md).
   - **Active PR:** add the new commits on top of the branch, and the PR picks them up. By default everything bound for prod goes into this one PR, even unrelated features. This is a deliberate team convention (a developer once asked "gabungkan saja ke prod-<nama>, kenapa dipisah"), so don't open a second branch or PR on your own. Some people also keep feature branches (`prod-<nama>-<fitur>`) with their own PR; use one only when the user names it. Update the PR's title and description afterwards.
   - **No active PR:** bring the branch up to `origin/prod`. If `git rev-list --count origin/prod..<branch>` prints 0, fast-forward with `git merge --ff-only origin/prod`. If not, run the script with `-Source <branch>`. When every commit is `InProd`, `PickedX` or `ContentInProd` (the last PR was squash-merged), reset the branch in the worktree with `git reset --hard origin/prod`. The reset is local and safe; the push afterwards needs `--force-with-lease=<branch>:<old sha>` and its own yes from the user. If the user would rather not force-push, merge instead: `git merge --no-ff origin/prod` adds one merge commit and keeps the push a normal one. When any commit is `Missing`, stop and ask, because it may be unmerged work.

## Step 4: Choose the commits

Start from the script output for the source branch. Then:

- **Keep only what the user asked for.** Leave out commits that are `InProd`, `PickedX`, `ContentInProd`, `Superseded` or `IgnoredOnly`, commits reverted later on the source (the script's `Reverted` column), merge commits, and environment-only commits, such as helpers that exist only to make testing on UAT easier or settings switched on for UAT. The user's project memory may list known ones; ask when unsure.
- **Check dependencies.** `MissingOnTarget` lists files the commit modifies that prod lacks. `UsesSourceOnly` lists files only the source has whose name appears in the lines the commit adds, such as an import of a UAT-only helper. Either one means the commit builds on earlier source-only work. If that work is the user's and belongs to the same feature, include it too. If it is someone else's, don't promote it: adapt the prod commit instead, or ask the user. Both columns work by file name, so a helper method added to a file prod also has slips past them; the build in step 6 catches those.
- **Order them oldest first,** the same order they have on the source.

When the list didn't come straight from the user's own SHAs, show it (SHA, date, author, subject) and get a yes before cherry-picking. Read each diff first and mark in the list what you can already see, so the user decides with it in front of them rather than after the cherry-pick:

- commits that need adapting (the dependency columns above);
- likely conflicts, where prod changed the same files since (`git log --oneline origin/<source>..origin/prod -- <file>`);
- commits that change behaviour beyond what their subject says, such as a "refactor" that drops a condition or guard.

If the personal settings are still unconfirmed, ask about them in the same message.

## Step 5: Cherry-pick

```powershell
git -c core.longpaths=true cherry-pick -x <oldest-sha> ... <newest-sha>
```

`-x` writes the source SHA into the message. Later checks and the PR description rely on it.

- **Commits that need adapting:** pick them one at a time instead of in the range. Cherry-pick, adapt, build, then `git commit --amend` with a line saying what was adapted, keeping the `(cherry picked from commit ...)` line. Picking the whole range at once leaves the unadapted, broken commit in the history.
- **Conflicts:** keep prod's current behaviour plus the intended change, and nothing more. Don't pull in dev-only flags, helpers, endpoints or config keys. For example, a dev-only `isActiveLiveChat` flag that doesn't exist in `ApiService.Prod.ts` would break the prod build. When the change needs a helper that only dev has, adapt the prod commit rather than promoting someone else's commit, and note it for the "Conflict resolution" section of the PR.
- **Hook failures:** when the pre-commit hook fails because `node_modules` is missing in the worktree, junction it from the main checkout, provided `package.json` and the lockfile match: `New-Item -ItemType Junction -Path <worktree>\node_modules -Target <main>\node_modules`. Before removing the worktree, remove the junction with `cmd /c rmdir`.
- **Lint errors:** compare them with the same file on `origin/prod`. Errors that are already on prod don't block. New ones do.

## Step 6: Verify on the prod worktree

- **Build** the affected projects (repos.md gives the commands). For tests, run the same tests on `origin/prod` first to get a baseline, because known failures exist on both sides. Only new failures count.
- **Check the diff scope:** read `git diff origin/prod...HEAD --stat` and then the diff, to confirm that only the chosen commits came along.
- **Scan for impact on prod users.** Look for anything that changes what prod users get beyond the feature itself: guards or feature flags removed, career or role conditions changed (for example, something prod hides from OS1 students), config or App Settings keys that prod lacks, data or schema migrations, and new settings that are needed at deploy time. Put these under "Impact / needs confirmation" in the PR description so the user can check them with the feature owner before approval.
- **Say plainly what you did not verify,** such as not running the page in a browser.

## Step 7: Push and open or update the PR

- **Push** after stating the target. Use `--force-with-lease` only in the reset case from step 3.
- **One PR per repo,** from the personal prod branch to `prod`, and never complete it. When both a backend and a frontend repo change, create the backend PR first, then the frontend PR with a link to it, and then add the frontend link to the backend PR's description.
- **Title:** short, conventional and ASCII only, for example `feat: Menu Search result labels; Kiro and CODY assistant dock`. `az` on Windows prints cp1252, so you can't confirm that non-ASCII characters were saved correctly.
- **Description:** in English, using the template in azure-devops-pr.md, and under 4000 characters, because the API rejects longer ones. Measure it before sending. azure-devops-pr.md also shows how to find each commit's source PR number from git.

## Step 8: Report back

Reply in the user's language, usually Indonesian, in this order:

1. One line saying what is now in the branch or PR, with the PR link.
2. A table with prod SHA, source SHA, source PR and subject.
3. Conflicts and how you resolved them.
4. Checks you ran, and what you didn't verify.
5. Points to confirm before the PR is approved (the impact scan).
6. What happens next: reviewer approval, the deploy order, and checks after deploy.

If the user corrects how promotions should work, or a repo turns out to differ from repos.md, record it in the project memory, and tell the user so they can propose the change to the shared skills repo (skills-binus). Editing the installed copy of this skill doesn't last, because the next update overwrites it.
