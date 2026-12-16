<#
.SYNOPSIS
    Lists commits on a source branch (dev/uat) and whether each one already reached a target branch (prod).

.DESCRIPTION
    Read-only. Runs only git log, cherry, diff-tree, show, ls-tree, for-each-ref, rev-list, merge-base and
    rev-parse. It does not fetch, check out, commit or push, so run `git fetch` yourself first if the refs
    must be current.

    Status per commit, strongest evidence first:
      InProd         the same patch is in the target (patch-id match), or the commit itself is
      PickedX        a target commit carries "cherry picked from commit <sha>" (git cherry-pick -x)
      SubjectMatch   a target commit has the same subject but a different patch: likely promoted with
                     adjusted context; confirm with `git range-diff <src>^! <target-commit>^!`
      ContentInProd  no matching commit, but every line it added that the source tip still has is in the
                     target's copy of the same file, and every line it removed that the source tip no longer
                     has is absent there too. Typical of work that reached prod through a squash merge or a
                     pick without -x. It compares lines, not their order, so a commit that only moves lines
                     looks promoted.
      Superseded     none of its changes are still in place on the source tip: later commits replaced or
                     reverted them. A later commit that builds on it may still need it as context.
      IgnoredOnly    every file it touches is under -IgnorePath
      Missing        none of the above

    Columns:
      Content          share of the commit's still-current changed lines that the target already has; blank
                       when nothing could be compared (whitespace, brackets, binary or very large files only)
      Reverted         "by <sha>" when a later source commit reverts it, "reverts <sha>" on the revert itself.
                       Finds "This reverts commit <sha>" and reverts whose message lists short SHAs, as
                       Azure DevOps PR reverts do
      MissingOnTarget  files it modifies or renames that the target lacks while the source tip still has
                       them: it builds on earlier source-only work
      UsesSourceOnly   files that only the source tip has and whose name appears in lines the commit adds
                       (an import, a class or helper name): it probably won't build on the target alone
      WaitingIn        with -Waiting: the branch ahead of the target (a personal prod branch) that already
                       carries it, by patch or -x trailer, or "(subject)" when only the subject matches

.PARAMETER Author
    Author names or e-mail addresses, matched case-insensitively, so 'budi' also finds 'budis'.

.PARAMETER Waiting
    Branches that may carry commits on their way to the target, such as 'origin/prod-budi*'. Wildcards are
    expanded against remote and local branches. The header shows each one's ahead/behind against the target.

.PARAMETER IgnorePath
    Folders or files left out of the content check and the file columns, such as agent plan folders or
    sample data that exist only on the source: '.plans,sampledata'.

.PARAMETER NoContentCheck
    Skip the content check (ContentInProd, Superseded, IgnoredOnly, Content, UsesSourceOnly). Faster, but
    squashed and re-applied work then shows as Missing.

.PARAMETER HideInProd
    Hide rows that need nothing: InProd, PickedX, ContentInProd, Superseded and IgnoredOnly.

.EXAMPLE
    pwsh -File Find-PendingCommits.ps1 -Repo C:\Project\SSG3-C1-AcademicServices -Source origin/dev -Target origin/prod -Author 'Budi Santoso,budis' -Waiting 'origin/prod-budi*' -Since 2026-11-01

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
    [string[]]$Waiting,
    [string[]]$IgnorePath,
    [int]$MaxCount = 300,
    [switch]$NoContentCheck,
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
$Waiting = Split-List $Waiting
$IgnorePath = @(Split-List $IgnorePath | ForEach-Object { $_.Replace('\', '/').Trim('/') } | Where-Object { $_ })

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

function Resolve-Ref([string]$Ref) {
    try { return (Invoke-Git rev-parse --verify --quiet "$Ref^{commit}")[0] }
    catch { throw "Ref '$Ref' was not found in $Repo. Fetch it first, for example: git -C `"$Repo`" fetch origin $($Ref -replace '^origin/', '')" }
}

# Git quotes a path that holds quotes, backslashes or control characters, and ends a diff header name
# that holds a space with a tab.
function ConvertFrom-GitPath([string]$Value) {
    $v = $Value.TrimEnd("`t")
    if ($v.Length -ge 2 -and $v.StartsWith('"') -and $v.EndsWith('"')) { $v = [regex]::Unescape($v.Substring(1, $v.Length - 2)) }
    return $v
}

function Test-Ignored([string]$File) {
    foreach ($p in $IgnorePath) { if ($File -eq $p -or $File.StartsWith("$p/", [StringComparison]::Ordinal)) { return $true } }
    return $false
}

function Get-Stem([string]$File) {
    $name = [System.IO.Path]::GetFileName($File)
    $dot = $name.IndexOf('.', 1)
    if ($dot -gt 0) { return $name.Substring(0, $dot) }
    return $name
}

# Lines that say nothing about a change on their own: brackets, separators, very short lines.
function Test-Trivial([string]$Text) { $Text.Length -lt 4 -or $Text -match '^[\{\}\(\)\[\];,<>/\*\s]*$' }

# Path -> blob size for every file in a tree.
function Get-Tree([string]$Ref) {
    $map = [System.Collections.Generic.Dictionary[string, long]]::new([StringComparer]::Ordinal)
    foreach ($line in (Invoke-Git ls-tree -r -l $Ref)) {
        $tab = $line.IndexOf("`t")
        if ($tab -lt 0) { continue }
        $meta = $line.Substring(0, $tab) -split '\s+'
        $size = 0L
        [void][long]::TryParse($meta[3], [ref]$size)
        $map[(ConvertFrom-GitPath $line.Substring($tab + 1))] = $size
    }
    return , $map
}

# --- Resolve refs -----------------------------------------------------------------------------------
$sourceSha = Resolve-Ref $Source
$targetSha = Resolve-Ref $Target

# FETCH_HEAD sits in the worktree's own git dir or in the shared one, depending on where `git fetch` ran.
$fetchTimes = foreach ($fh in @((Invoke-Git rev-parse --git-path FETCH_HEAD)[0], (Join-Path (Invoke-Git rev-parse --git-common-dir)[0] 'FETCH_HEAD'))) {
    if (-not [System.IO.Path]::IsPathRooted($fh)) { $fh = Join-Path $Repo $fh }
    if (Test-Path -LiteralPath $fh) { (Get-Item -LiteralPath $fh).LastWriteTime }
}
$lastFetch = if ($fetchTimes) { ($fetchTimes | Sort-Object -Descending | Select-Object -First 1).ToString('yyyy-MM-dd HH:mm') } else { 'unknown' }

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

# Source-only commits by SHA prefix, to resolve the short SHAs that revert messages carry.
$byPrefix = @{}
foreach ($full in (Invoke-Git rev-list "$Target..$Source")) {
    $key = $full.Substring(0, 7)
    if (-not $byPrefix.ContainsKey($key)) { $byPrefix[$key] = [System.Collections.Generic.List[string]]::new() }
    $byPrefix[$key].Add($full)
}
function Resolve-Short([string]$Token) {
    if ($Token.Length -lt 7 -or -not $byPrefix.ContainsKey($Token.Substring(0, 7))) { return $null }
    $hits = @($byPrefix[$Token.Substring(0, 7)] | Where-Object { $_.StartsWith($Token) })
    if ($hits.Count -eq 1) { return $hits[0] }
    return $null
}

# Reverts on the source side: git's "This reverts commit <sha>", and messages such as Azure DevOps'
# "Reverts PR <n>:" that list the reverted commits by short SHA.
$revertedBy = @{}    # reverted full sha -> reverting short sha
$reverts = @{}       # reverting full sha -> reverted short shas
$revertLog = (Invoke-Git log --regexp-ignore-case --extended-regexp '--grep=^revert|this reverts commit'"--format=%H%x1f%h%x1f%B%x1e" "$Target..$Source") -join "`n"
foreach ($record in ($revertLog -split [char]0x1e)) {
    $parts = $record.Trim("`n", "`r") -split [char]0x1f
    if ($parts.Count -lt 3) { continue }
    $full = $parts[0].Trim(); $short = $parts[1].Trim()
    $message = ($parts[2] -split "`n" | Where-Object { $_ -notmatch 'cherry picked from commit' }) -join "`n"
    $found = foreach ($m in [regex]::Matches($message, '\b[0-9a-f]{7,40}\b')) { Resolve-Short $m.Value }
    foreach ($r in @($found | Where-Object { $_ -and $_ -ne $full } | Select-Object -Unique)) {
        $revertedBy[$r] = $short
        if (-not $reverts.ContainsKey($full)) { $reverts[$full] = @() }
        $reverts[$full] += $r.Substring(0, $short.Length)
    }
}

$targetTree = Get-Tree $Target
$sourceTree = Get-Tree $Source

# Branches that may already carry commits on their way to the target.
$waitInfo = @()
$waitingIn = @{}     # source full sha -> branch
$waitSubjects = @{}  # subject -> "branch (subject)"
foreach ($w in $Waiting) {
    $refs = if ($w -match '[*?\[]') {
        @(Invoke-Git for-each-ref '--format=%(refname:short)' "refs/remotes/$w" "refs/heads/$w")
    } else {
        [void](Resolve-Ref $w); @($w)
    }
    if (-not $refs) { Write-Warning "No branch matches -Waiting '$w'."; continue }
    foreach ($ref in $refs) {
        if ($ref -eq $Target -or $ref -eq $Source) { continue }
        $ahead = [int](Invoke-Git rev-list --count --no-merges "$Target..$ref")[0]
        $behind = [int](Invoke-Git rev-list --count "$ref..$Target")[0]
        $waitInfo += [pscustomobject]@{ Ref = $ref; Ahead = $ahead; Behind = $behind }
        if ($ahead -eq 0) { continue }
        foreach ($line in (Invoke-Git log --no-merges --cherry-mark --right-only '--format=%m%x1f%H' "$ref...$Source")) {
            $p = $line -split [char]0x1f
            if ($p[0] -eq '=' -and -not $waitingIn.ContainsKey($p[1])) { $waitingIn[$p[1]] = $ref }
        }
        $log = (Invoke-Git log --no-merges '--format=%s%x1f%b%x1e' "$Target..$ref") -join "`n"
        foreach ($record in ($log -split [char]0x1e)) {
            $parts = $record.Trim("`n", "`r") -split [char]0x1f
            if ($parts.Count -lt 2) { continue }
            foreach ($m in [regex]::Matches($parts[1], 'cherry picked from commit ([0-9a-f]{40})')) {
                if (-not $waitingIn.ContainsKey($m.Groups[1].Value)) { $waitingIn[$m.Groups[1].Value] = $ref }
            }
            $subj = $parts[0].Trim()
            if ($subj -and -not $waitSubjects.ContainsKey($subj)) { $waitSubjects[$subj] = "$ref (subject)" }
        }
    }
}

# --- Content check helpers --------------------------------------------------------------------------
$maxFileBytes = 5MB
$maxCommitLines = 5000
$tooLarge = [object]::new()
$lineCache = @{}
function Get-LineSet([string]$Ref, $Tree, [string]$File) {
    $key = "$Ref`n$File"
    if (-not $lineCache.ContainsKey($key)) {
        $set = $null
        if ($Tree.ContainsKey($File)) {
            if ($Tree[$File] -gt $maxFileBytes) { $set = $tooLarge }
            else {
                $set = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
                foreach ($l in (Invoke-Git show "$Ref`:$File")) { [void]$set.Add($l.Trim()) }
            }
        }
        $lineCache[$key] = $set
    }
    $value = $lineCache[$key]
    if ($null -eq $value) { return $null }
    return , $value
}

# Files that only the source tip has, by file name without extension, for UsesSourceOnly. Names that
# also occur in the target, and short ones, say too little to count.
$stemPaths = @{}
$stemRegex = $null
if (-not $NoContentCheck) {
    $targetStems = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($f in $targetTree.Keys) { [void]$targetStems.Add((Get-Stem $f)) }
    foreach ($f in $sourceTree.Keys) {
        if ($targetTree.ContainsKey($f) -or (Test-Ignored $f)) { continue }
        $stem = Get-Stem $f
        if ($stem.Length -lt 5 -or $targetStems.Contains($stem)) { continue }
        if (-not $stemPaths.ContainsKey($stem)) { $stemPaths[$stem] = [System.Collections.Generic.List[string]]::new() }
        $stemPaths[$stem].Add($f)
    }
    if ($stemPaths.Count) {
        $alternatives = ($stemPaths.Keys | Sort-Object Length -Descending | ForEach-Object { [regex]::Escape($_) }) -join '|'
        $stemRegex = [regex]::new("(?<![A-Za-z0-9_])($alternatives)(?![A-Za-z0-9_])")
    }
}

function Measure-Content([string]$Full) {
    $r = [pscustomobject]@{ Files = 0; IgnoredFiles = 0; Compared = 0; Relevant = 0; Matched = 0; Uses = @() }
    $touched = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $skip = [System.Collections.Generic.List[string]]::new()
    foreach ($p in $IgnorePath) { $skip.Add(":(exclude,literal)$p") }
    foreach ($line in (Invoke-Git diff-tree --no-commit-id -r --root --numstat --no-renames $Full)) {
        $cols = $line -split "`t", 3
        if ($cols.Count -lt 3) { continue }
        $file = ConvertFrom-GitPath $cols[2]
        [void]$touched.Add($file)
        $r.Files++
        if (Test-Ignored $file) { $r.IgnoredFiles++; continue }
        if ($cols[0] -ne '-' -and ([int]$cols[0] + [int]$cols[1]) -gt $maxCommitLines) {
            $skip.Add(":(exclude,literal)$file")
        }
    }
    $showArgs = @('show', '--format=', '--no-color', '--no-ext-diff', '--no-renames', '-U0', '--src-prefix=a/', '--dst-prefix=b/', $Full)
    if ($skip.Count) { $showArgs += @('--') + $skip }
    $added = [System.Collections.Generic.List[string]]::new()
    $inHeader = $false; $old = $null; $new = $null
    foreach ($line in (Invoke-Git @showArgs)) {
        if ($line.StartsWith('diff --git ')) { $inHeader = $true; $old = $null; $new = $null; continue }
        if ($inHeader) {
            if ($line.StartsWith('--- ')) { $n = ConvertFrom-GitPath $line.Substring(4); $old = if ($n -eq '/dev/null') { $null } else { $n.Substring(2) } }
            elseif ($line.StartsWith('+++ ')) { $n = ConvertFrom-GitPath $line.Substring(4); $new = if ($n -eq '/dev/null') { $null } else { $n.Substring(2) } }
            elseif ($line.StartsWith('@@')) { $inHeader = $false }
            continue
        }
        if ($line.Length -eq 0 -or $line.StartsWith('@@')) { continue }
        $sign = $line[0]
        if ($sign -ne '+' -and $sign -ne '-') { continue }
        $text = $line.Substring(1)
        if ($sign -eq '+') { $added.Add($text) }
        $t = $text.Trim()
        if (Test-Trivial $t) { continue }
        $file = if ($sign -eq '+') { $new } else { $old }
        if (-not $file) { continue }
        $src = Get-LineSet $Source $sourceTree $file
        $tgt = Get-LineSet $Target $targetTree $file
        if ([object]::ReferenceEquals($src, $tooLarge) -or [object]::ReferenceEquals($tgt, $tooLarge)) { continue }
        $r.Compared++
        $inSrc = ($null -ne $src) -and $src.Contains($t)
        $inTgt = ($null -ne $tgt) -and $tgt.Contains($t)
        if ($sign -eq '+') {
            if ($inSrc) { $r.Relevant++; if ($inTgt) { $r.Matched++ } }
        } elseif (-not $inSrc) {
            $r.Relevant++; if (-not $inTgt) { $r.Matched++ }
        }
    }
    if ($stemRegex) {
        $uses = foreach ($text in $added) {
            foreach ($m in $stemRegex.Matches($text)) {
                foreach ($p in $stemPaths[$m.Value]) { if (-not $touched.Contains($p)) { $p } }
            }
        }
        $r.Uses = @($uses | Select-Object -Unique)
    }
    return $r
}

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
    if ($authorArgs) { $authorArgs += '--regexp-ignore-case' }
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

    $content = $null; $percent = $null; $uses = @()
    if (-not $NoContentCheck -and -not $isMerge -and $status -in @('Missing', 'SubjectMatch')) {
        $content = Measure-Content $full
        if ($content.Relevant -gt 0) { $percent = [int][math]::Floor(100 * $content.Matched / $content.Relevant) }
        if ($status -eq 'Missing') {
            if ($content.Files -gt 0 -and $content.IgnoredFiles -eq $content.Files) { $status = 'IgnoredOnly' }
            elseif ($content.Compared -gt 0 -and $content.Matched -eq $content.Relevant) {
                # A reverted commit can keep a few common lines that happen to exist on both sides.
                $status = if ($content.Relevant -eq 0 -or $revertedBy.ContainsKey($full)) { 'Superseded' } else { 'ContentInProd' }
            }
        }
    }

    $pending = $status -in @('Missing', 'SubjectMatch')
    $missingFiles = @()
    if ($pending -and -not $isMerge) {
        foreach ($entry in (Invoke-Git diff-tree --no-commit-id -r --name-status -M $full)) {
            $cols = $entry -split "`t"
            $kind = $cols[0].Substring(0, 1)
            if ($kind -in @('M', 'T')) { $file = ConvertFrom-GitPath $cols[1]; $now = $file }
            elseif ($kind -eq 'R') { $file = ConvertFrom-GitPath $cols[1]; $now = ConvertFrom-GitPath $cols[2] }
            else { continue }
            if ((Test-Ignored $file) -or $targetTree.ContainsKey($file)) { continue }
            if ($sourceTree.ContainsKey($now)) { $missingFiles += $file }
        }
        if ($content) { $uses = $content.Uses }
    }

    $wait = ''
    if ($pending) {
        if ($waitingIn.ContainsKey($full)) { $wait = $waitingIn[$full] }
        elseif ($waitSubjects.ContainsKey($subject)) { $wait = $waitSubjects[$subject] }
    }

    [pscustomobject]@{
        Status          = $status
        Commit          = $short
        Date            = $date
        Author          = $authorName
        Subject         = $subject
        Content         = $percent
        TargetCommit    = $targetCommit
        WaitingIn       = $wait
        Reverted        = if ($revertedBy.ContainsKey($full)) { "by $($revertedBy[$full])" }
                          elseif ($reverts.ContainsKey($full)) { "reverts $($reverts[$full] -join ', ')" }
                          else { '' }
        Merge           = [bool]$isMerge
        MissingOnTarget = $missingFiles
        UsesSourceOnly  = $uses
        FullSha         = $full
    }
}

$rows = @($rows)
$allCounts = $rows | Group-Object Status | ForEach-Object { "$($_.Name)=$($_.Count)" }
if ($HideInProd) { $rows = @($rows | Where-Object Status -notin @('InProd', 'PickedX', 'ContentInProd', 'Superseded', 'IgnoredOnly')) }

# Cherry-picking goes oldest first, so show that order. git log lists newest first; -Commit keeps
# the order given, so sort those by commit time.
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
        LastFetch = $lastFetch; ContentCheck = (-not $NoContentCheck); IgnorePath = $IgnorePath
        Waiting = $waitInfo; Counts = $allCounts; Commits = $rows
    } | ConvertTo-Json -Depth 4
    return
}

Write-Host "Source $Source @ $($sourceSha.Substring(0,9))  ->  Target $Target @ $($targetSha.Substring(0,9))  (last fetch in this repo, any branch: $lastFetch)"
foreach ($w in $waitInfo) { Write-Host ("Waiting: {0} is {1} commit(s) ahead of and {2} behind {3}" -f $w.Ref, $w.Ahead, $w.Behind, $Target) }
Write-Host 'Oldest first. Statuses: InProd | PickedX | SubjectMatch (confirm with range-diff) | ContentInProd | Superseded | IgnoredOnly | Missing'
if (-not $rows) { Write-Host 'No matching commits.'; if ($allCounts) { Write-Host ($allCounts -join '  ') }; return }

$columns = @('Status', 'Commit', 'Date', 'Author',
    @{ Name = 'Subject'; Expression = { if ($_.Subject.Length -gt 60) { $_.Subject.Substring(0, 57) + '...' } else { $_.Subject } } })
if (-not $NoContentCheck) { $columns += @{ Name = 'Content'; Expression = { if ($null -ne $_.Content) { "$($_.Content)%" } } } }
$columns += 'TargetCommit'
if ($Waiting) { $columns += 'WaitingIn' }
$columns += 'Reverted'
$columns += @{ Name = 'MissingOnTarget'; Expression = { ($_.MissingOnTarget | Select-Object -First 3) -join ', ' } }
if ($rows | Where-Object { $_.UsesSourceOnly.Count }) {
    $columns += @{ Name = 'UsesSourceOnly'; Expression = { ($_.UsesSourceOnly | Select-Object -First 3) -join ', ' } }
}
# A wide fixed width keeps Format-Table from silently dropping the last columns in a narrow console.
$rows | Format-Table -AutoSize -Property $columns | Out-String -Width 400 | Write-Host
Write-Host ($allCounts -join '  ')
