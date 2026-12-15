<#
.SYNOPSIS
    Installs the skills in this repo into the skill folders of the AI agents on this machine.

.DESCRIPTION
    By default each skill is linked (a directory junction on Windows, a symlink elsewhere) to this clone,
    so `git pull` updates every agent at once. -Copy makes independent copies instead; run the script
    again after each `git pull`. -Project always copies, because links to your clone mean nothing to
    other people who check out that project.

    The script only ever replaces or removes folders it created itself: links that point into this
    repo's skills/ folder, and copies marked with a .skills-binus file. Any other folder with the same
    name, for example one installed with `npx skills`, is left alone and reported as skipped.

    Global skill folders, as documented by the `skills` CLI (github.com/vercel-labs/skills, docs/agents.md):
      claude    ~/.claude/skills
      codex     ~/.agents/skills           (also read by other agents that follow the .agents convention)
      cursor    ~/.cursor/skills
      copilot   ~/.copilot/skills
      gemini    ~/.gemini/skills
      opencode  ~/.config/opencode/skills
      windsurf  ~/.codeium/windsurf/skills
      kiro      ~/.kiro/skills
    For any other agent, use `npx skills add` (see README.md) or copy the folder by hand.

.PARAMETER Agent
    'auto' (default): every agent above whose home folder exists. 'all': every agent above.
    Or a list: -Agent claude,codex
.PARAMETER Skill
    Only these skills (default: all in skills/).
.PARAMETER Project
    Install into a project's .claude/skills and .agents/skills instead of your home folder (copies).
.PARAMETER Copy
    Copy instead of link.
.PARAMETER Uninstall
    Remove what this script installed. Folders it didn't create are left alone.
.PARAMETER HomeDir
    Home folder to install into (default: your home). Mostly for testing.

.EXAMPLE
    pwsh -NoProfile -File tools/install.ps1
.EXAMPLE
    pwsh -NoProfile -File tools/install.ps1 -Agent claude,codex -Skill binus-promote-to-prod
.EXAMPLE
    pwsh -NoProfile -File tools/install.ps1 -Project C:\Project\SSG3-C1-AcademicServices
.EXAMPLE
    pwsh -NoProfile -File tools/install.ps1 -Uninstall
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [string[]]$Agent = @('auto'),
    [string[]]$Skill,
    [string]$Project,
    [switch]$Copy,
    [switch]$Uninstall,
    [string]$HomeDir = [Environment]::GetFolderPath('UserProfile')
)

$ErrorActionPreference = 'Stop'
$marker = '.skills-binus'
$repoRoot = Split-Path -Parent $PSScriptRoot
$skillsRoot = Join-Path $repoRoot 'skills'

# Script blocks only: under -WhatIf, `ForEach-Object <MemberName>` asks ShouldProcess and returns nothing
function Split-List([string[]]$values) { @($values | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ }) }

# name -> skill folder (relative to home) and the folder whose presence means the agent is installed
$agents = [ordered]@{
    claude   = @{ Dir = '.claude/skills';             Detect = '.claude' }
    codex    = @{ Dir = '.agents/skills';             Detect = '.codex' }
    cursor   = @{ Dir = '.cursor/skills';             Detect = '.cursor' }
    copilot  = @{ Dir = '.copilot/skills';            Detect = '.copilot' }
    gemini   = @{ Dir = '.gemini/skills';             Detect = '.gemini' }
    opencode = @{ Dir = '.config/opencode/skills';    Detect = '.config/opencode' }
    windsurf = @{ Dir = '.codeium/windsurf/skills';   Detect = '.codeium/windsurf' }
    kiro     = @{ Dir = '.kiro/skills';               Detect = '.kiro' }
}

# Which skills
$available = @(Get-ChildItem -Directory $skillsRoot | Where-Object { Test-Path (Join-Path $_.FullName 'SKILL.md') } | ForEach-Object { $_.Name })
$wanted = if ($Skill) { Split-List $Skill } else { $available }
$unknownSkills = @($wanted | Where-Object { $_ -notin $available })
if ($unknownSkills) { throw "Unknown skill(s): $($unknownSkills -join ', '). Available: $($available -join ', ')" }

# Which target folders
$targets = [System.Collections.Generic.List[object]]::new()
if ($Project) {
    $projectRoot = (Resolve-Path -LiteralPath $Project).Path
    $Copy = $true
    $targets.Add(@{ Agent = 'claude (project)'; Path = Join-Path $projectRoot '.claude/skills' })
    $targets.Add(@{ Agent = 'other agents (project)'; Path = Join-Path $projectRoot '.agents/skills' })
}
else {
    $agentList = Split-List $Agent
    $names = switch ($agentList) {
        'auto' { $agents.Keys | Where-Object { Test-Path (Join-Path $HomeDir $agents[$_].Detect) } }
        'all' { $agents.Keys }
        default { $_ }
    }
    $names = @($names | Select-Object -Unique)
    $unknownAgents = @($names | Where-Object { -not $agents.Contains($_) })
    if ($unknownAgents) { throw "Unknown agent(s): $($unknownAgents -join ', '). Known: $($agents.Keys -join ', '), or auto / all" }
    if (-not $names) { throw "No supported agent found under $HomeDir. Name one with -Agent, e.g. -Agent claude" }
    foreach ($n in $names) { $targets.Add(@{ Agent = $n; Path = Join-Path $HomeDir $agents[$n].Dir }) }
}

function Get-LinkTarget([string]$path) {
    $item = Get-Item -LiteralPath $path -Force
    if ($item.LinkType -notin 'Junction', 'SymbolicLink') { return $null }
    $t = [string]@($item.Target)[0]
    if (-not [System.IO.Path]::IsPathRooted($t)) { $t = Join-Path (Split-Path -Parent $path) $t }
    return [System.IO.Path]::GetFullPath($t).TrimEnd('\', '/')
}

function Test-OwnedLink([string]$path) {
    $full = Get-LinkTarget $path
    if (-not $full) { return $false }
    return $full.StartsWith([System.IO.Path]::GetFullPath($skillsRoot).TrimEnd('\', '/') + [System.IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)
}

function Remove-Owned([string]$path) {
    $item = Get-Item -LiteralPath $path -Force
    if ($item.LinkType) {
        # Remove the link itself, never what it points to
        if ($IsWindows) { [System.IO.Directory]::Delete($path, $false) } else { [System.IO.File]::Delete($path) }
    }
    else { Remove-Item -LiteralPath $path -Recurse -Force }
}

$results = [System.Collections.Generic.List[object]]::new()
$seen = @{}
foreach ($t in $targets) {
    $key = [System.IO.Path]::GetFullPath($t.Path).ToLowerInvariant()
    if ($seen[$key]) { continue }  # two agents sharing one folder
    $seen[$key] = $true

    foreach ($s in $wanted) {
        $src = Join-Path $skillsRoot $s
        $dest = Join-Path $t.Path $s
        $exists = Test-Path -LiteralPath $dest
        $isLink = $exists -and (Get-Item -LiteralPath $dest -Force).LinkType
        $owned = $exists -and ((Test-OwnedLink $dest) -or (-not $isLink -and (Test-Path (Join-Path $dest $marker))))
        $action = $null

        if ($Uninstall) {
            if (-not $exists) { continue }
            if (-not $owned) { $action = 'skipped: not installed by this script' }
            elseif ($PSCmdlet.ShouldProcess($dest, 'Remove')) { Remove-Owned $dest; $action = 'removed' }
        }
        elseif ($exists -and -not $owned) {
            $action = 'skipped: a folder with this name already exists (installed another way?)'
        }
        elseif ($isLink -and -not $Copy -and (Get-LinkTarget $dest) -eq [System.IO.Path]::GetFullPath($src).TrimEnd('\', '/')) {
            $action = 'already linked'
        }
        elseif ($PSCmdlet.ShouldProcess($dest, $(if ($Copy) { 'Copy skill' } else { 'Link skill' }))) {
            if ($exists) { Remove-Owned $dest }
            New-Item -ItemType Directory -Force -Path $t.Path | Out-Null
            if ($Copy) {
                Copy-Item -LiteralPath $src -Destination $dest -Recurse
                Get-ChildItem -LiteralPath $dest -Directory -Filter evals | Remove-Item -Recurse -Force
                Set-Content -LiteralPath (Join-Path $dest $marker) -Value "Copied from $src by skills-binus/tools/install.ps1. Run it again to update." -Encoding utf8NoBOM
                $action = if ($exists) { 'copied (replaced)' } else { 'copied' }
            }
            else {
                $type = if ($IsWindows) { 'Junction' } else { 'SymbolicLink' }
                New-Item -ItemType $type -Path $dest -Target $src | Out-Null
                $action = if ($exists) { 'linked (replaced)' } else { 'linked' }
            }
        }
        if ($action) { $results.Add([pscustomobject]@{ Agent = $t.Agent; Skill = $s; Result = $action; Path = $dest }) }
    }
}

if ($results.Count) { $results | Format-Table -AutoSize | Out-String -Width 300 | Write-Host }
else { Write-Host 'Nothing to do.' }
if (-not $Uninstall -and -not $Copy -and @($results | Where-Object Result -like 'linked*').Count) {
    Write-Host "Linked to $skillsRoot. Update later with: git -C `"$repoRoot`" pull" -ForegroundColor Cyan
}
if (@($results | Where-Object Result -like 'skipped*').Count) {
    Write-Host 'Skipped folders were left untouched. Remove them yourself (or with the tool that installed them) and run again.' -ForegroundColor Yellow
}
Write-Host 'Restart the agent, or start a new session, so it picks up the changes.'
