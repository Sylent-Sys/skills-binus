<#
.SYNOPSIS
    Builds dist/<skill>.zip for each skill, for uploading to Claude (claude.ai or Claude Desktop)
    where your organization allows custom skills.

.DESCRIPTION
    Runs tools/validate.ps1 first and stops on errors. Each zip holds the skill folder at its root
    (<skill>/SKILL.md, references/, scripts/, ...) and leaves out evals/ and dotfiles.

.EXAMPLE
    pwsh -NoProfile -File tools/package.ps1
.EXAMPLE
    pwsh -NoProfile -File tools/package.ps1 -Skill binus-promote-to-prod
#>
[CmdletBinding()]
param([string[]]$Skill)

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
& (Join-Path $PSScriptRoot 'validate.ps1') -Root $repoRoot
if ($LASTEXITCODE) { throw 'Validation failed; fix the errors above first.' }

$dist = Join-Path $repoRoot 'dist'
New-Item -ItemType Directory -Force $dist | Out-Null
$names = if ($Skill) { @($Skill | ForEach-Object { $_ -split ',' } | ForEach-Object Trim) } else { @(Get-ChildItem -Directory (Join-Path $repoRoot 'skills') | ForEach-Object Name) }

Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
foreach ($n in $names) {
    $src = Join-Path $repoRoot "skills/$n"
    if (-not (Test-Path (Join-Path $src 'SKILL.md'))) { throw "No skill named $n" }
    $zipPath = Join-Path $dist "$n.zip"
    if (Test-Path $zipPath) { Remove-Item -LiteralPath $zipPath }
    $zip = [System.IO.Compression.ZipFile]::Open($zipPath, 'Create')
    try {
        Get-ChildItem -File -Recurse $src | ForEach-Object {
            $rel = [System.IO.Path]::GetRelativePath($src, $_.FullName).Replace('\', '/')
            if ($rel -match '(^|/)(evals|\.[^/]*)(/|$)') { return }
            [System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, $_.FullName, "$n/$rel") | Out-Null
        }
    }
    finally { $zip.Dispose() }
    Write-Host "Built $zipPath"
}
