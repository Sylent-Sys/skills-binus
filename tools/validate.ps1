<#
.SYNOPSIS
    Checks every skill under skills/ against the Agent Skills spec (agentskills.io) and this repo's rules.

.DESCRIPTION
    Read-only unless -UpdateMarketplace is given. Errors make the script exit with code 1; warnings don't.

    Per skill:
      - SKILL.md exists, with YAML frontmatter between two '---' lines
      - name: 1-64 chars, lowercase letters, digits and single hyphens, equal to the folder name
      - description: 1-1024 chars, no '<' or '>' (claude.ai rejects them on upload)
      - compatibility: at most 500 chars; metadata: a map of string values
      - relative markdown links point at files that exist
      - no secrets (keys, tokens, private keys); warnings for local user paths and binus email addresses
      - warnings: SKILL.md over 500 lines, frontmatter keys outside the spec, .sh files with CRLF
    Repo:
      - .claude-plugin/marketplace.json lists exactly the skills in skills/ (fix with -UpdateMarketplace)
      - README.md mentions every skill
      - every ```mermaid block in the repo's markdown renders with mermaid-cli (mmdc), the way GitHub
        would show it. Without mmdc this is a warning; -SkipMermaid skips it on purpose.

    The frontmatter parser handles the YAML subset these skills use: 'key: value', quoted values,
    block scalars (> and |) and one level of nested map. For a full check, also run
    `skills-ref validate skills/<name>` from github.com/agentskills/agentskills.

.EXAMPLE
    pwsh -NoProfile -File tools/validate.ps1
.EXAMPLE
    pwsh -NoProfile -File tools/validate.ps1 -UpdateMarketplace
.EXAMPLE
    pwsh -NoProfile -File tools/validate.ps1 -SkipMermaid    # quick run without rendering diagrams
#>
[CmdletBinding()]
param(
    [string]$Root = (Split-Path -Parent $PSScriptRoot),
    [switch]$UpdateMarketplace,
    [switch]$SkipMermaid
)

$ErrorActionPreference = 'Stop'
$script:errors = [System.Collections.Generic.List[string]]::new()
$script:warnings = [System.Collections.Generic.List[string]]::new()
function Add-Err([string]$msg) { $script:errors.Add($msg) }
function Add-Warn([string]$msg) { $script:warnings.Add($msg) }

$specKeys = 'name', 'description', 'license', 'compatibility', 'metadata', 'allowed-tools'

function Read-Frontmatter([string[]]$lines, [string]$where) {
    if ($lines.Count -lt 3 -or $lines[0].Trim() -ne '---') { Add-Err "${where}: SKILL.md must start with a '---' frontmatter line"; return $null }
    $end = -1
    for ($i = 1; $i -lt $lines.Count; $i++) { if ($lines[$i].Trim() -eq '---') { $end = $i; break } }
    if ($end -lt 0) { Add-Err "${where}: frontmatter has no closing '---'"; return $null }

    $fm = [ordered]@{}
    $i = 1
    while ($i -lt $end) {
        $line = $lines[$i]
        if ($line -match '^\s*(#.*)?$') { $i++; continue }
        if ($line -notmatch '^([A-Za-z0-9_-]+):\s*(.*)$') { Add-Err "${where}: can't parse frontmatter line $($i + 1): $line"; $i++; continue }
        $key = $Matches[1]; $val = $Matches[2].TrimEnd()
        $i++
        if ($val -match '^[>|][+-]?$') {
            $folded = $val.StartsWith('>')
            $parts = [System.Collections.Generic.List[string]]::new()
            while ($i -lt $end -and ($lines[$i] -match '^\s+\S' -or $lines[$i] -match '^\s*$')) { $parts.Add($lines[$i].Trim()); $i++ }
            $fm[$key] = if ($folded) { ($parts -join ' ').Trim() } else { ($parts -join "`n").Trim() }
        }
        elseif ($val -eq '') {
            $map = [ordered]@{}
            while ($i -lt $end -and $lines[$i] -match '^\s+([A-Za-z0-9_.-]+):\s*(.*)$') {
                $map[$Matches[1]] = $Matches[2].Trim().Trim('"').Trim("'")
                $i++
            }
            $fm[$key] = $map
        }
        else {
            if ($val -match '^"(.*)"$' -or $val -match "^'(.*)'$") { $val = $Matches[1] }
            $fm[$key] = $val
        }
    }
    return @{ Data = $fm; BodyStart = $end + 1 }
}

$secretPatterns = [ordered]@{
    'private key'               = '-----BEGIN [A-Z ]*PRIVATE KEY-----'
    'Azure storage/Cosmos key'  = '(?i)AccountKey=[A-Za-z0-9+/=]{20,}'
    'Azure SAS signature'       = '(?i)[?&]sig=[A-Za-z0-9%+/=]{20,}'
    'connection string password'= '(?i)(password|pwd)\s*=\s*[^;\s<>{}$]{6,}'
    'GitHub token'              = '\bgh[pousr]_[A-Za-z0-9]{30,}'
    'AWS access key'            = '\bAKIA[0-9A-Z]{16}\b'
    'Slack token'               = '\bxox[abpr]-[A-Za-z0-9-]{10,}'
    'JWT'                       = '\beyJ[A-Za-z0-9_-]{15,}\.eyJ[A-Za-z0-9_-]{15,}\.'
    'OpenAI-style key'          = '\bsk-[A-Za-z0-9_-]{32,}'
}
$personalPatterns = [ordered]@{
    'local user path' = '(?i)\b[A-Z]:\\Users\\(?!<|\.\.\.)[^\\\s<>`"'']+'
    'home path'       = '(?i)/(home|Users)/(?!<)[a-z][a-z0-9._-]+/'
    'binus email'     = '(?i)\b[A-Za-z0-9._%+-]+@binus\.(edu|ac\.id)\b'
    'security detail' = '(?i)\b(bypass|backdoor)\w*'
}

$skillsDir = Join-Path $Root 'skills'
if (-not (Test-Path $skillsDir)) { Write-Host "No skills/ folder under $Root" -ForegroundColor Red; exit 1 }
$skillDirs = @(Get-ChildItem -Directory $skillsDir | Where-Object { $_.Name -notlike '.*' } | Sort-Object Name)

foreach ($dir in $skillDirs) {
    $where = "skills/$($dir.Name)"
    $skillFile = Get-ChildItem -File $dir.FullName | Where-Object { $_.Name -ceq 'SKILL.md' }
    if (-not $skillFile) { Add-Err "${where}: no SKILL.md (the file name is case-sensitive on Linux and macOS)"; continue }

    $lines = Get-Content -LiteralPath $skillFile.FullName -Encoding utf8
    $parsed = Read-Frontmatter $lines $where
    if (-not $parsed) { continue }
    $fm = $parsed.Data

    $name = $fm['name']
    if (-not $name) { Add-Err "${where}: frontmatter has no name" }
    else {
        if ($name.Length -gt 64) { Add-Err "${where}: name is longer than 64 characters" }
        if ($name -cnotmatch '^[a-z0-9]+(-[a-z0-9]+)*$') { Add-Err "${where}: name '$name' may hold only lowercase letters, digits and single hyphens, not at either end" }
        if ($name -cne $dir.Name) { Add-Err "${where}: name '$name' must equal the folder name '$($dir.Name)'" }
    }

    $desc = $fm['description']
    if (-not $desc) { Add-Err "${where}: frontmatter has no description" }
    else {
        if ($desc.Length -gt 1024) { Add-Err "${where}: description is $($desc.Length) characters; the limit is 1024" }
        if ($desc -match '[<>]') { Add-Err "${where}: description contains '<' or '>', which claude.ai rejects on upload" }
        if ($desc.Length -lt 80) { Add-Warn "${where}: description is short ($($desc.Length) chars). Say what the skill does and when to use it, with the words users actually type" }
    }

    if ($fm.Contains('compatibility') -and ([string]$fm['compatibility']).Length -gt 500) { Add-Err "${where}: compatibility is longer than 500 characters" }
    if ($fm.Contains('metadata') -and $fm['metadata'] -isnot [System.Collections.IDictionary]) { Add-Err "${where}: metadata must be a map of key: value lines" }
    foreach ($k in $fm.Keys) { if ($k -notin $specKeys) { Add-Warn "${where}: frontmatter key '$k' is not in the Agent Skills spec; agents other than the one it was written for may ignore it" } }

    $bodyLines = $lines.Count - $parsed.BodyStart
    if ($lines.Count -gt 500) { Add-Warn "${where}: SKILL.md has $($lines.Count) lines; keep it under 500 and move detail into references/" }
    if ($bodyLines -lt 3) { Add-Err "${where}: SKILL.md has no instructions after the frontmatter" }

    # Every file of the skill: links, secrets, personal data, line endings
    foreach ($f in Get-ChildItem -File -Recurse -Force $dir.FullName) {
        $rel = [System.IO.Path]::GetRelativePath($Root, $f.FullName).Replace('\', '/')
        if ($f.Length -gt 2MB) { Add-Warn "${rel}: larger than 2 MB" ; continue }
        $bytes = [System.IO.File]::ReadAllBytes($f.FullName)
        if ($bytes -contains 0) { continue }  # binary
        $text = [System.Text.Encoding]::UTF8.GetString($bytes)

        foreach ($p in $secretPatterns.GetEnumerator()) {
            if ($text -match $p.Value) { Add-Err "${rel}: looks like it contains a secret ($($p.Key)). Replace it with a placeholder and rotate the real one" }
        }
        foreach ($p in $personalPatterns.GetEnumerator()) {
            $m = [regex]::Match($text, $p.Value)
            if ($m.Success) { Add-Warn "${rel}: $($p.Key) '$($m.Value)'. Shared skills should use placeholders such as <user> or <nama>" }
        }
        if ($f.Extension -eq '.sh' -and $text.Contains("`r`n")) { Add-Warn "${rel}: CRLF line endings break bash; save it with LF" }

        if ($f.Extension -eq '.md') {
            foreach ($m in [regex]::Matches($text, '\]\(([^)\s#]+)(#[^)]*)?\)')) {
                $target = $m.Groups[1].Value
                if ($target -match '^[a-z][a-z0-9+.-]*:' -or $target.StartsWith('/')) { continue }
                if ($target -match '[<>]') { continue }
                $resolved = Join-Path $f.DirectoryName ([uri]::UnescapeDataString($target))
                if (-not (Test-Path -LiteralPath $resolved)) { Add-Err "${rel}: link to '$target', which doesn't exist" }
            }
        }
    }
}

# Repo-level: marketplace and README
$names = @($skillDirs | ForEach-Object Name)
$expected = @($names | ForEach-Object { "./skills/$_" })
$mpPath = Join-Path $Root '.claude-plugin/marketplace.json'
if (-not (Test-Path $mpPath)) { Add-Err '.claude-plugin/marketplace.json is missing' }
else {
    $mp = Get-Content -Raw -LiteralPath $mpPath | ConvertFrom-Json -AsHashtable
    $plugin = @($mp.plugins | Where-Object { $_.source -in './', '.' }) | Select-Object -First 1
    if (-not $plugin) { Add-Err 'marketplace.json has no plugin with "source": "./"' }
    else {
        $listed = @($plugin.skills)
        $diff = Compare-Object -ReferenceObject $expected -DifferenceObject $listed
        if ($diff) {
            if ($UpdateMarketplace) {
                $plugin.skills = $expected
                ($mp | ConvertTo-Json -Depth 10) + "`n" | Set-Content -LiteralPath $mpPath -Encoding utf8NoBOM -NoNewline
                Write-Host "Updated marketplace.json: $($expected.Count) skill(s) listed." -ForegroundColor Cyan
            }
            else {
                $missing = @($diff | Where-Object SideIndicator -eq '<=' | ForEach-Object InputObject)
                $extra = @($diff | Where-Object SideIndicator -eq '=>' | ForEach-Object InputObject)
                if ($missing) { Add-Err "marketplace.json doesn't list: $($missing -join ', '). Run with -UpdateMarketplace" }
                if ($extra) { Add-Err "marketplace.json lists skills that don't exist: $($extra -join ', '). Run with -UpdateMarketplace" }
            }
        }
    }
}

$readmePath = Join-Path $Root 'README.md'
if (Test-Path $readmePath) {
    $readme = Get-Content -Raw -LiteralPath $readmePath
    foreach ($n in $names) { if ($readme -notmatch [regex]::Escape($n)) { Add-Warn "README.md doesn't mention $n; add it to the skill list" } }
}
else { Add-Warn 'README.md is missing' }

# Mermaid diagrams in the repo's markdown. GitHub renders them, so a broken one shows as an error box,
# and agents copy them from templates and guides. Placeholders must sit inside quoted labels.
$mdFiles = @(Get-ChildItem -LiteralPath $Root -Recurse -File -Filter *.md -Force | Where-Object {
    [System.IO.Path]::GetRelativePath($Root, $_.FullName).Replace('\', '/') -notmatch '(^|/)(\.git|node_modules|dist|\.agents|[^/]*-workspace)(/|$)'
})
$mermaidBlocks = @(foreach ($f in $mdFiles) {
    $ls = @(Get-Content -LiteralPath $f.FullName -Encoding utf8)
    for ($i = 0; $i -lt $ls.Count; $i++) {
        if ($ls[$i] -notmatch '^\s*```\s*mermaid\s*$') { continue }
        $j = $i + 1
        while ($j -lt $ls.Count -and $ls[$j] -notmatch '^\s*```\s*$') { $j++ }
        [pscustomobject]@{
            Rel  = [System.IO.Path]::GetRelativePath($Root, $f.FullName).Replace('\', '/')
            Line = $i + 1
            Text = if ($j -gt $i + 1) { $ls[($i + 1)..($j - 1)] -join "`n" } else { '' }
        }
        $i = $j
    }
})
if ($mermaidBlocks.Count -and -not $SkipMermaid) {
    $mmdc = Get-Command mmdc -ErrorAction SilentlyContinue
    if (-not $mmdc) {
        Add-Warn "$($mermaidBlocks.Count) Mermaid diagram(s) not rendered: mermaid-cli isn't installed (npm i -g @mermaid-js/mermaid-cli). Pass -SkipMermaid to skip on purpose"
    }
    else {
        $tmp = Join-Path ([System.IO.Path]::GetTempPath()) ('validate-mermaid-' + [guid]::NewGuid().ToString('n'))
        New-Item -ItemType Directory $tmp | Out-Null
        try {
            $n = 0
            foreach ($b in $mermaidBlocks) {
                $n++
                $src = Join-Path $tmp "d$n.mmd"
                Set-Content -LiteralPath $src -Value $b.Text -Encoding utf8NoBOM
                $out = @(& $mmdc.Source -i $src -o (Join-Path $tmp "d$n.svg") 2>&1 | ForEach-Object { "$_" })
                if ($LASTEXITCODE) {
                    $msg = @($out | Where-Object { $_ -match 'Parse error|Lexical error|Expecting|^\s*Error:' } | Select-Object -First 3) -join ' '
                    if (-not $msg) { $msg = $out | Select-Object -Last 1 }
                    $at = if ($msg -match 'on line (\d+)') { $b.Line + [int]$Matches[1] } else { $b.Line }
                    Add-Err "$($b.Rel):${at}: Mermaid diagram doesn't render, so GitHub shows an error box: $($msg -replace '\s+', ' ')"
                }
            }
            Write-Host "Rendered $n Mermaid diagram(s) with mermaid-cli."
        }
        finally { Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue }
    }
}

# Report
Write-Host "Checked $($names.Count) skill(s): $($names -join ', ')"
foreach ($w in $script:warnings) { Write-Host "WARN  $w" -ForegroundColor Yellow }
foreach ($e in $script:errors) { Write-Host "ERROR $e" -ForegroundColor Red }
if ($script:errors.Count) { Write-Host "$($script:errors.Count) error(s), $($script:warnings.Count) warning(s)." -ForegroundColor Red; exit 1 }
Write-Host "OK: no errors, $($script:warnings.Count) warning(s)." -ForegroundColor Green
exit 0
