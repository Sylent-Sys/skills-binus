<#
.SYNOPSIS
    Lists commits on a source branch (dev/uat) and whether each one already reached a target branch (prod).

.DESCRIPTION
    Read-only. Runs only git log, cherry, diff-tree, ls-tree and rev-parse. It does not fetch, check out,
    commit or push, so run `git fetch` yourself first if the refs must be current.

    Status per commit:
      InProd        the same patch exists in the target (patch-id match), or the commit itself is in it
      PickedX       a target commit carries "cherry picked from commit <sha>" (git cherry-pick -x)
      SubjectMatch  a target commit has the same subject but a different patch: likely promoted with
                    adjusted context; confirm with `git range-diff <src>^! <target-commit>^!`
      Missing       nothing equivalent found in the target

    Extra columns:
      Reverted         a later commit on the source says "This reverts commit <sha>"
      MissingOnTarget  files the commit modifies, deletes or renames that do not exist in the target,
                       a sign that it depends on earlier source-only work (only for non-InProd commits)

.EXAMPLE
    pwsh -File Find-PendingCommits.ps1 -Repo C:\Project\SSG3-C1-AcademicServices -Source origin/dev -Target origin/prod -Author 'Budi Santoso,budis' -Since 2026-11-01

.EXAMPLE
    pwsh -File Find-PendingCommits.ps1 -Repo . -Source origin/dev -Commit 19a651d8,eb0c5d1f -Target origin/prod-budi-universal
#>
[CmdletBinding()]
param(
    [string]$Repo = (Get-Location).Path,
    [Parameter(Mandatory)][string]$Source,
    [string]$Target = 'origin/prod',
    [string[]]$Author,
    [string]$Since,
    [string[]]$Path,
    [string[]]$Commit,
    [int]$MaxCount = 300,
    [switch]$HideInProd,
    [switch]$Json
)

$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false)

# `pwsh -File` passes "a,b" as one string, so accept comma-separated lists as well as arrays.
function Split-List([string[]]$Value) { @($Value | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ }) }
$Author = Split-List $Author
$Path = Split-List $Path
$Commit = Split-List $Commit

function Invoke-Git {
    param([Parameter(ValueFromRemainingArguments)][string[]]$GitArgs)
    $all = & git -C $Repo -c core.quotepath=off -c i18n.logOutputEncoding=UTF-8 @GitArgs 2>&1
    $exit = $LASTEXITCODE
    $out = @($all | Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] } | ForEach-Object { "$_" })
    if ($exit -ne 0) {
        $err = ($all | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] }) -join "`n"
        throw "git $($GitArgs -join ' ') failed ($exit): $err"
    }
    return , $out
}

# --- Resolve refs -----------------------------------------------------------------------------------
$sourceSha = (Invoke-Git rev-parse --verify --quiet "$Source^{commit}")[0]
$targetSha = (Invoke-Git rev-parse --verify --quiet "$Target^{commit}")[0]

$fetchHead = (Invoke-Git rev-parse --git-path FETCH_HEAD)[0]
if (-not [System.IO.Path]::IsPathRooted($fetchHead)) { $fetchHead = Join-Path $Repo $fetchHead }
$lastFetch = if (Test-Path $fetchHead) { (Get-Item $fetchHead).LastWriteTime.ToString('yyyy-MM-dd HH:mm') } else { 'unknown' }

# --- Lookups built once -----------------------------------------------------------------------------
$sinceArgs = @(); if ($Since) { $sinceArgs = @("--since=$Since") }
$pathArgs = @(); if ($Path) { $pathArgs = @('--') + $Path }

# Target commits that are not on the source: where cherry-picks of source commits live.
$pickedFrom = @{}    # source full sha -> target short sha (from -x trailers)
$subjectMap = @{}    # subject -> target short sha
# Records end with 0x1e and a body can span several lines, so join the output before splitting.
$targetLog = (Invoke-Git log --no-merges "--format=%h%x1f%s%x1f%b%x1e" "$Source..$Target") -join "`n"
foreach ($record in ($targetLog -split [char]0x1e)) {
    $parts = $record.Trim("`n", "`r") -split [char]0x1f
    if ($parts.Count -lt 2) { continue }
    $short = $parts[0].Trim(); $subject = $parts[1].Trim()
    if ($subject -and -not $subjectMap.ContainsKey($subject)) { $subjectMap[$subject] = $short }
    if ($parts.Count -ge 3) {
        foreach ($m in [regex]::Matches($parts[2], 'cherry picked from commit ([0-9a-f]{40})')) {
            $pickedFrom[$m.Groups[1].Value] = $short
        }
    }
}

# Reverts on the source side.
$revertedBy = @{}    # reverted full sha -> reverting short sha
$reverts = @{}       # reverting short sha -> reverted short sha
$revertLog = (Invoke-Git log "--format=%h%x1f%b%x1e" -F "--grep=This reverts commit" "$Target..$Source") -join "`n"
foreach ($record in ($revertLog -split [char]0x1e)) {
    $parts = $record.Trim("`n", "`r") -split [char]0x1f
    if ($parts.Count -lt 2) { continue }
    foreach ($m in [regex]::Matches($parts[1], 'This reverts commit ([0-9a-f]{40})')) {
        $revertedBy[$m.Groups[1].Value] = $parts[0].Trim()
        $reverts[$parts[0].Trim()] = $m.Groups[1].Value.Substring(0, $parts[0].Trim().Length)
    }
}

$targetFiles = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
foreach ($f in (Invoke-Git ls-tree -r --name-only $Target)) { [void]$targetFiles.Add($f) }

# --- Candidate commits ------------------------------------------------------------------------------
$fmt = '--format=%m%x1f%H%x1f%h%x1f%ad%x1f%an%x1f%s'
$candidates = @()

if ($Commit) {
    foreach ($c in $Commit) {
        $info = (Invoke-Git log -1 --date=short $fmt $c)[0] -split [char]0x1f
        $full = $info[1]
        $parents = @((Invoke-Git rev-list --parents -n 1 $full)[0] -split ' ').Count - 1
        $mark = '+'
        & git -C $Repo merge-base --is-ancestor $full $Target 2>$null
        if ($LASTEXITCODE -eq 0) {
            $mark = '='
        } elseif ($parents -eq 1) {
            # `git cherry <upstream> <head> <limit>` checks just this commit against the upstream side.
            $cherry = Invoke-Git cherry $Target $full "$full^"
            if ($cherry.Count -gt 0 -and $cherry[0].StartsWith('-')) { $mark = '=' }
        }
        $candidates += , @($mark, $full, $info[2], $info[3], $info[4], $info[5], ($parents -gt 1))
    }
} else {
    $authorArgs = @(); foreach ($a in $Author) { $authorArgs += "--author=$a" }
    $logArgs = @('log', '--no-merges', '--cherry-mark', '--right-only', '--date=short', "-n$MaxCount", $fmt) +
        $sinceArgs + $authorArgs + @("$Target...$Source") + $pathArgs
    foreach ($line in (Invoke-Git @logArgs)) {
        if (-not $line) { continue }
        $p = $line -split [char]0x1f
        $candidates += , @($p[0], $p[1], $p[2], $p[3], $p[4], $p[5], $false)
    }
}

# --- Classify ---------------------------------------------------------------------------------------
$rows = foreach ($c in $candidates) {
    $mark, $full, $short, $date, $authorName, $subject, $isMerge = $c
    $status = 'Missing'; $targetCommit = ''
    if ($mark -eq '=') { $status = 'InProd' }
    elseif ($pickedFrom.ContainsKey($full)) { $status = 'PickedX'; $targetCommit = $pickedFrom[$full] }
    elseif ($subjectMap.ContainsKey($subject)) { $status = 'SubjectMatch'; $targetCommit = $subjectMap[$subject] }

    $missingFiles = @()
    if ($status -ne 'InProd' -and -not $isMerge) {
        foreach ($entry in (Invoke-Git diff-tree --no-commit-id -r --name-status -M $full)) {
            $cols = $entry -split "`t"
            $kind = $cols[0].Substring(0, 1)
            if ($kind -in @('M', 'D', 'R', 'C', 'T')) {
                $file = $cols[1]
                if (-not $targetFiles.Contains($file)) { $missingFiles += $file }
            }
        }
    }

    [pscustomobject]@{
        Status          = $status
        Commit          = $short
        Date            = $date
        Author          = $authorName
        Subject         = $subject
        TargetCommit    = $targetCommit
        Reverted        = if ($revertedBy.ContainsKey($full)) { "by $($revertedBy[$full])" }
                          elseif ($reverts.ContainsKey($short)) { "reverts $($reverts[$short])" }
                          else { '' }
        Merge           = [bool]$isMerge
        MissingOnTarget = $missingFiles
        FullSha         = $full
    }
}

if ($HideInProd) { $rows = @($rows | Where-Object Status -ne 'InProd') }

# Cherry-picking goes oldest first, so show that order. git log lists newest first; -Commit keeps
# the order given, so sort those by commit time.
$rows = @($rows)
if ($Commit) {
    $time = @{}
    foreach ($r in $rows) { $time[$r.FullSha] = [long](Invoke-Git log -1 --format=%ct $r.FullSha)[0] }
    $rows = @($rows | Sort-Object -Stable { $time[$_.FullSha] })
} else {
    [array]::Reverse($rows)
}

if ($Json) {
    [pscustomobject]@{
        Source = $Source; SourceSha = $sourceSha; Target = $Target; TargetSha = $targetSha
        LastFetch = $lastFetch; Commits = $rows
    } | ConvertTo-Json -Depth 4
    return
}

Write-Host "Source $Source @ $($sourceSha.Substring(0,9))  ->  Target $Target @ $($targetSha.Substring(0,9))  (last fetch: $lastFetch)"
Write-Host "Oldest first. Statuses: InProd | PickedX | SubjectMatch (confirm with range-diff) | Missing"
if (-not $rows) { Write-Host 'No matching commits.'; return }
# A wide fixed width keeps Format-Table from silently dropping the last columns in a narrow console.
$rows | Format-Table -AutoSize Status, Commit, Date, Author,
    @{ Name = 'Subject'; Expression = { if ($_.Subject.Length -gt 70) { $_.Subject.Substring(0, 67) + '...' } else { $_.Subject } } },
    TargetCommit, Reverted,
    @{ Name = 'MissingOnTarget'; Expression = { ($_.MissingOnTarget | Select-Object -First 3) -join ', ' } } |
    Out-String -Width 400 | Write-Host
$counts = $rows | Group-Object Status | ForEach-Object { "$($_.Name)=$($_.Count)" }
Write-Host ($counts -join '  ')
