# Per-repo conventions

These are the conventions recorded while working in these repos up to December 2026. When something here disagrees with what the repo shows, trust the repo, and tell the user so the shared skill can be corrected.

All repos live under `https://dev.azure.com/itbinus/<project>/_git/<repo>`, usually checked out side by side in the user's checkout folder (see "Personal settings" in SKILL.md).

**Personal branches.** `<nama>` below is the developer's name as it appears in their branches. The patterns are the ones seen so far and differ between repos and people, so confirm the real names with `git branch -r --list 'origin/*<nama>*'` before using them.

**Git identity.** Commit with the BINUS work identity (name plus binus.edu address), not the machine's global identity, which may be personal. Check before each push.

**Author names.** People commit under several names, so collect them by e-mail (see "Personal settings" in SKILL.md). Squashed or old work has no matching commit in prod; the script's content check (`ContentInProd`) covers it.

## SSG3-C1-AcademicServices (frontend, React)

| Item | Value |
|---|---|
| Source | `dev`. Personal branch such as `dev-universal-<nama>`, with a PR to `dev` |
| Dev PR | Complete it when asked, with a no-fast-forward merge, keeping the source branch |
| Prod branch | `prod-<nama>`, with a PR to `prod` that is never completed. Everything bound for prod goes into this single PR |
| Prod worktree | `<checkout folder>\SSG3-C1-AcademicServices-prod`, next to the main checkout. Always use `git -c core.longpaths=true` there |
| `node_modules` | A junction to the main checkout. The pre-commit hook runs ESLint on `cherry-pick --continue` and fails without it |
| Repo id (for `az rest`) | Look it up with `az repos show` (see azure-devops-pr.md) |

Gotchas:
- `src/.../ApiService.Prod.ts` holds prod-only config. Flags and endpoints that exist only in the dev `ApiService` must not reach prod code.
- Prod already has ESLint `react/react-in-jsx-scope` errors in the Kiro files (`KiroLauncher.tsx`, `KiroModal.tsx`). They don't block.
- The live chat is deliberately hidden from OS1 (BINUS Online) students on prod. Any commit that lifts that restriction is an impact item to confirm.
- The Menu Search backend lives in `SSG1-AcademicServicesBION-API`, not here.

## SSG3-C1-ThesisApp (backend, .NET 6 Azure Functions) and SSG3-C1-ThesisWebApp (frontend)

| Item | Value |
|---|---|
| Source | `uat`. Personal branch such as `uat-<nama>`, with a PR to `uat` |
| Prod branch | `prod-<nama>` in both repos, with a PR to `prod` that is never completed. Feature branches such as `prod-<nama>-<fitur>` exist too; `-Waiting 'origin/prod-<nama>*'` covers them all |
| Prod worktree | A temporary worktree is fine. Delete it afterwards |
| PR order | Backend PR first, then the frontend PR with a link to it, then add the frontend link to the backend description |
| Source PR merges | Both `Merged PR <n>: ...` and `Merge pull request <n> from ...` occur |

Gotchas:
- **Never promote** UAT-only commits, such as helpers that exist only to make testing on UAT easier. Check the user's project memory for known ones, or ask. The same goes for commits that were later reverted on `uat`.
- `uat` and `prod` share little history (they diverged around September 2026), so most of a developer's older commits show as `ContentInProd` rather than `InProd`. That is expected.
- `uat` holds folders that never go to prod: agent working folders (such as `.hermes/` and `.kilo/`) and sample-data folders. Pass them with `-IgnorePath`, and leave them out of cherry-picks.
- UAT has helpers that prod lacks, for example `ThesisJourneyHelper.GetTotalCompleteStage` from commit `7fe95fce`. That one is a method in a file prod also has, so the script's dependency columns don't flag it and only the build does. When a change needs such a helper and the helper's commit isn't the user's, adapt the prod commit instead of promoting that commit, and record it under "Conflict resolution".
- **Disk:** the backend build output is about 360 MB and the frontend about 700 MB. In the worktree, build only BLL, DAL and Tests (about 150 MB).
- **Backend tests** (`Binus.ThesisApp.BLL.Tests`): both `uat` and `prod` have known failing tests, so run a baseline on `origin/prod` first. As of 2026-11-11, `ExaminerAvailabilityTests.cs` didn't compile on prod because of missing usings. Leave that file out locally to run the other tests.
- **Frontend:** `pnpm install --frozen-lockfile`. `pnpm run typecheck` and `pnpm test` have failures in unrelated modules that were already there, so look only at the changed files. Junction `node_modules` from the main checkout when `package.json` and the lockfile match.

## SSG1-AcademicServicesBION-API (.NET 6 Azure Functions, Cosmos DB, Redis, Azure OpenAI)

| Item | Value |
|---|---|
| Source | `dev`. Personal branch such as `dev-<nama>-universal`, with a PR to `dev` |
| Prod branch | Such as `prod-<nama>-universal`, with a PR to `prod` |

Gotchas:
- `git cherry` reports Menu Search cherry-picks as missing because the context lines in `Startup.cs` differ (DI registrations). Use `git range-diff` to decide. The script's `SubjectMatch` status flags these cases.

## SSG3-C5-BinusOnlineAPI

| Item | Value |
|---|---|
| Source | `uat`. Personal branch such as `uat-universal-<nama>` (variants exist), with a PR to `uat` |
| Before working | Bring the personal branch in line with `origin/uat`. Fast-forward only when the branch has no commits of its own and the tree is clean. Ask before pushing |
| Prod flow | Not recorded yet. Ask the user, then suggest adding it here |

## Adding a repo

Copy one of the sections above and fill in what you learned: source branch, personal branch pattern, prod worktree, build and test commands, and the gotchas that cost time. Leave out personal names, local paths and secrets.
