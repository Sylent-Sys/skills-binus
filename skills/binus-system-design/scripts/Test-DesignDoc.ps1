<#
.SYNOPSIS
    Checks a system design document written from assets/design-doc-template.md.

.DESCRIPTION
    Read-only. Exit code 1 when there are errors, 0 otherwise (warnings don't fail).

    Errors:
      - a required section is missing or empty (Full: all 24; Light: the sections marked [Full/Light])
      - a section says "Tidak berlaku" / "Not applicable" without a reason
      - template placeholders {{...}} left in the text (inside code blocks, only the template's own)
      - an ID defined twice in its own section; references to IDs that are never defined
      - an active FR with no row in the test plan, or not mentioned in any section that realises it
        (to-be, architecture, interaction, data, API, UI, security)
      - the open-questions section has neither Q-xx rows nor "Tidak ada"
      - a Mermaid block with an unknown diagram type or unbalanced block/`end` lines
    Warnings:
      - a BR that no test row or no design section refers to; an NFR without a verification method
      - TODO/TBD/FIXME outside the open questions; Mermaid labels likely to break
      - email addresses or key-like strings (the document shouldn't hold personal data or secrets)

    An ID counts as defined only in the first cell of a table row in its own section (FR in the
    functional requirements, T in the test plan, ...), or as a "### D-xx" heading in the decisions.
    Other tables, such as a traceability matrix, may start rows with IDs; those count as references.

    Headings are matched in Indonesian or English after any leading number ("7. ", "7.1 "), so a
    translated document still checks. Passing means the structure holds, not that the design is
    complete: the review checklist still applies.
    -Render also renders each Mermaid block with mermaid-cli (mmdc) when it is installed.

.EXAMPLE
    pwsh -NoProfile -File Test-DesignDoc.ps1 -Path docs/design/2026-12-cuti-akademik.md -Mode Full
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Path,
    [ValidateSet('Full', 'Light')][string]$Mode = 'Full',
    [switch]$Render
)

$ErrorActionPreference = 'Stop'
if (-not (Test-Path -LiteralPath $Path)) { Write-Host "Not found: $Path" -ForegroundColor Red; exit 2 }
$errors = [System.Collections.Generic.List[string]]::new()
$warnings = [System.Collections.Generic.List[string]]::new()

# Strip HTML comments but keep line numbers
$raw = [System.IO.File]::ReadAllText((Resolve-Path -LiteralPath $Path))
$text = [regex]::Replace($raw, '<!--[\s\S]*?-->', { param($m) "`n" * ([regex]::Matches($m.Value, "`n").Count) })
$lines = $text -split "\r?\n"

# Mask code blocks for prose checks (IDs inside JSON examples still count as references)
$inFence = $false
$isCode = [bool[]]::new($lines.Count)
for ($i = 0; $i -lt $lines.Count; $i++) {
    if ($lines[$i] -match '^\s*(```|:::)') { $isCode[$i] = $true; $inFence = -not $inFence; continue }
    $isCode[$i] = $inFence
}

# Sections: key, pattern for the start of the heading (after its number), required in Light mode
$sectionDefs = @(
    @('summary',      'ringkasan|executive summary|summary',                   $true),
    @('background',   'latar belakang|background',                             $true),
    @('scope',        'ruang lingkup|lingkup|scope',                           $true),
    @('roles',        'peran|roles?\b|aktor|actors?\b|pemangku|stakeholders?', $false),
    @('asis',         'kondisi saat ini|as-is|current state',                  $false),
    @('tobe',         'proses yang diusulkan|proses to-be|to-be|proposed',     $false),
    @('fr',           'kebutuhan fungsional|functional requirements?',         $true),
    @('br',           'aturan bisnis|business rules?',                         $true),
    @('nfr',          'kebutuhan non-fungsional|non-functional',               $false),
    @('architecture', 'arsitektur|architecture',                               $false),
    @('interaction',  'desain interaksi|interaction|sequence',                 $true),
    @('data',         'model data|data model',                                 $true),
    @('api',          'kontrak api|api\b',                                     $true),
    @('ui',           'antarmuka|user interface|ui\b',                         $false),
    @('security',     'keamanan|security',                                     $true),
    @('observability','observabilitas|observability|monitoring',               $false),
    @('config',       'konfigurasi|configuration',                             $true),
    @('release',      'migrasi|rilis|release|migration|deploy',                $true),
    @('test',         'rencana pengujian|pengujian|test',                      $true),
    @('decisions',    'keputusan|design decisions|decisions?\b',               $true),
    @('risks',        'risiko|risks?\b',                                       $false),
    @('assumptions',  'asumsi|assumptions?\b',                                 $true),
    @('questions',    'pertanyaan terbuka|open questions?',                    $true),
    @('history',      'riwayat|change history|revision|version history',       $true)
)
# Sections where a requirement is realised
$designKeys = 'tobe', 'architecture', 'interaction', 'data', 'api', 'ui', 'security'
# The section where each ID prefix is defined
$owner = @{ FR = 'fr'; BR = 'br'; NFR = 'nfr'; T = 'test'; R = 'risks'; A = 'assumptions'; Q = 'questions'; D = 'decisions' }

# Split into level-2 sections
$headings = @()
for ($i = 0; $i -lt $lines.Count; $i++) {
    if (-not $isCode[$i] -and $lines[$i] -match '^##\s+(.+?)\s*$') {
        $title = $Matches[1]
        $headings += [pscustomobject]@{ Line = $i; Title = $title; Name = ($title -replace '^\s*(\d+(\.\d+)*\.?|[IVX]+\.)\s+', '').Trim() }
    }
}
$sections = @{}
$used = @{}
foreach ($def in $sectionDefs) {
    $key, $pattern, $light = $def
    $h = $headings | Where-Object { -not $used[$_.Line] -and $_.Name -match "(?i)^($pattern)" } | Select-Object -First 1
    if (-not $h) {
        if ($Mode -eq 'Full' -or $light) { $errors.Add("Missing section: $key (a '## ' heading starting with $($pattern -replace '\\b|\?', '' -replace '\|', ' / '))") }
        continue
    }
    $used[$h.Line] = $true
    $next = $headings | Where-Object { $_.Line -gt $h.Line } | Select-Object -First 1
    $end = if ($next) { $next.Line - 1 } else { $lines.Count - 1 }
    $body = if ($end -gt $h.Line) { ($lines[($h.Line + 1)..$end] -join "`n") } else { '' }
    $sections[$key] = [pscustomobject]@{ Title = $h.Title; Start = $h.Line; End = $end; Body = $body }

    $plain = ($body -replace '\s+', ' ').Trim()
    if (-not $plain) { $errors.Add("Section '$($h.Title)' (line $($h.Line + 1)) is empty") }
    elseif ($plain -match '(?i)^(tidak berlaku|not applicable|n/?a)\s*[:.\-–—]?\s*$') { $errors.Add("Section '$($h.Title)' says not applicable without a reason") }
    elseif ($Mode -eq 'Full' -and -not $light -and $plain -match '(?i)^(tidak berlaku|not applicable)') { $warnings.Add("Section '$($h.Title)' is marked not applicable in a Full design") }
}

function Test-InSection([int]$line, [string[]]$keys) {
    foreach ($k in $keys) { $s = $sections[$k]; if ($s -and $line -gt $s.Start -and $line -le $s.End) { return $true } }
    return $false
}

# Placeholders and TODOs. Inside code blocks only the template's own placeholders count, so an example
# that legitimately uses {{...}} (an email template, a Handlebars snippet) doesn't fail.
$templatePath = Join-Path $PSScriptRoot '..' 'assets' 'design-doc-template.md'
$templatePh = if (Test-Path -LiteralPath $templatePath) {
    @([regex]::Matches([System.IO.File]::ReadAllText($templatePath), '\{\{[^}]*\}\}') | ForEach-Object { $_.Value } | Sort-Object -Unique)
} else { $null }
for ($i = 0; $i -lt $lines.Count; $i++) {
    foreach ($m in [regex]::Matches($lines[$i], '\{\{[^}]*\}\}')) {
        if (-not $isCode[$i] -or $null -eq $templatePh -or $templatePh -contains $m.Value) { $errors.Add("Line $($i + 1): template placeholder left: $($m.Value)") }
    }
    if (-not $isCode[$i] -and -not (Test-InSection $i @('questions')) -and $lines[$i] -match '\b(TODO|TBD|FIXME)\b') { $warnings.Add("Line $($i + 1): $($Matches[1]) outside the open questions") }
}

# IDs: a definition is the first cell of a table row in the ID's own section (or a ### D-xx heading
# in the decisions); every other occurrence is a reference.
$idPattern = '\b(FR|BR|NFR|T|R|A|Q|D)-\d{2,3}\b'
$defs = @{}
for ($i = 0; $i -lt $lines.Count; $i++) {
    if ($isCode[$i]) { continue }
    $id = $null
    if ($lines[$i] -match '^\|\s*((FR|BR|NFR|T|R|A|Q)-\d{2,3})\s*\|') { $id = $Matches[1] }
    elseif ($lines[$i] -match '^###\s+(D-\d{2,3})\b') { $id = $Matches[1] }
    if (-not $id) { continue }
    $ownKey = $owner[($id -split '-')[0]]
    if ($sections[$ownKey] -and -not (Test-InSection $i @($ownKey))) { continue }  # e.g. a traceability matrix
    if ($defs.ContainsKey($id)) { $errors.Add("Line $($i + 1): $id is defined twice (first on line $($defs[$id].Line + 1))"); continue }
    $defs[$id] = [pscustomobject]@{ Line = $i; Cancelled = $lines[$i] -match '(?i)dibatalkan|cancelled' }
    if ($id -like 'NFR-*') {
        $cells = @($lines[$i].Trim().Trim('|').Split('|') | ForEach-Object { $_.Trim() })
        if ($cells.Count -ge 4 -and -not $cells[-1]) { $warnings.Add("Line $($i + 1): $id has no verification method") }
    }
}
$refs = @{}
for ($i = 0; $i -lt $lines.Count; $i++) {
    foreach ($m in [regex]::Matches($lines[$i], $idPattern)) {
        $id = $m.Value
        if ($defs.ContainsKey($id) -and $defs[$id].Line -eq $i -and $lines[$i].IndexOf($id) -eq $m.Index) { continue }  # the definition itself
        if (-not $refs.ContainsKey($id)) { $refs[$id] = [System.Collections.Generic.List[int]]::new() }
        $refs[$id].Add($i)
    }
}
foreach ($id in $refs.Keys) {
    if (-not $defs.ContainsKey($id) -and $id -notmatch '^(FR|BR|NFR|T|R|A|Q|D)-0+$') { $errors.Add("Line $($refs[$id][0] + 1): $id is referenced but never defined") }
}
function Test-InTestRow([int]$line) { (Test-InSection $line @('test')) -and $lines[$line] -match '^\|\s*T-\d{2,3}\s*\|' }
$frs = @($defs.Keys | Where-Object { $_ -like 'FR-*' -and -not $defs[$_].Cancelled } | Sort-Object)
foreach ($fr in $frs) {
    $r = if ($refs.ContainsKey($fr)) { $refs[$fr] } else { @() }
    if (-not ($r | Where-Object { Test-InTestRow $_ })) { $errors.Add("$fr has no test: no T-xx row in the test plan refers to it") }
    if (-not ($r | Where-Object { Test-InSection $_ $designKeys })) { $errors.Add("$fr is not traced to the design: mention it where it is realised (to-be process, architecture, interaction, data, API, UI or security)") }
}
foreach ($br in @($defs.Keys | Where-Object { $_ -like 'BR-*' -and -not $defs[$_].Cancelled } | Sort-Object)) {
    $r = if ($refs.ContainsKey($br)) { $refs[$br] } else { @() }
    if (-not ($r | Where-Object { Test-InTestRow $_ })) { $warnings.Add("$br has no T-xx row in the test plan") }
    if (-not ($r | Where-Object { Test-InSection $_ $designKeys })) { $warnings.Add("$br is not enforced anywhere in the design: name the API validation, constraint or job that enforces it") }
}
if ($sections['questions'] -and -not ($defs.Keys | Where-Object { $_ -like 'Q-*' }) -and $sections['questions'].Body -notmatch '(?i)tidak ada|none') {
    $errors.Add("Open questions: list Q-xx rows, or write 'Tidak ada'")
}

# Mermaid blocks
$types = '^(flowchart|graph|sequenceDiagram|erDiagram|stateDiagram(-v2)?|classDiagram|gantt|journey|pie|mindmap|timeline|C4Context|C4Container|C4Component|quadrantChart|requirementDiagram|gitGraph)\b'
$blocks = @()
for ($i = 0; $i -lt $lines.Count; $i++) {
    if ($lines[$i] -match '^\s*(```\s*mermaid|:::\s*mermaid)\s*$') {
        $close = if ($Matches[1] -like ':::*') { '^\s*:::\s*$' } else { '^\s*```\s*$' }
        $j = $i + 1
        while ($j -lt $lines.Count -and $lines[$j] -notmatch $close) { $j++ }
        $blocks += [pscustomobject]@{ Start = $i; Lines = if ($j -gt $i + 1) { $lines[($i + 1)..($j - 1)] } else { @() } }
        $i = $j
    }
}
foreach ($b in $blocks) {
    $at = "Mermaid block at line $($b.Start + 1)"
    $content = @($b.Lines | Where-Object { $_.Trim() -and $_.Trim() -notmatch '^%%' })
    if (-not $content) { $errors.Add("${at}: empty"); continue }
    if ($content[0].Trim() -notmatch $types) { $errors.Add("${at}: unknown diagram type '$($content[0].Trim())'") }
    $open = @($content | Where-Object { $_ -match '^\s*(subgraph|alt|opt|loop|par|critical|rect|break|box)\b' }).Count
    $ends = @($content | Where-Object { $_ -match '^\s*end\s*$' }).Count
    if ($open -ne $ends) { $errors.Add("${at}: $open block(s) opened (subgraph/alt/opt/loop/par/...) but $ends 'end' line(s)") }
    if ($content -match '(-->|---|==>|-\.->)\s*end\b|^\s*end\s*(-->|---)') { $warnings.Add("${at}: 'end' used as a node ID; rename it") }
    if ($content -match '\w\[[^"\]]*[()][^"\]]*\]') { $warnings.Add("${at}: unquoted label with parentheses; write it as A[""label (x)""]") }
}
if ($Render) {
    $mmdc = Get-Command mmdc -ErrorAction SilentlyContinue
    if (-not $mmdc) { $warnings.Add('-Render: mmdc (mermaid-cli) is not installed; skipped rendering') }
    else {
        $tmp = Join-Path ([System.IO.Path]::GetTempPath()) ("design-doc-" + [guid]::NewGuid().ToString('n'))
        New-Item -ItemType Directory $tmp | Out-Null
        try {
            $n = 0
            foreach ($b in $blocks) {
                $n++; $src = Join-Path $tmp "d$n.mmd"
                Set-Content -LiteralPath $src -Value ($b.Lines -join "`n") -Encoding utf8NoBOM
                $out = @(& $mmdc.Source -i $src -o (Join-Path $tmp "d$n.svg") 2>&1 | ForEach-Object { "$_" })
                if ($LASTEXITCODE) {
                    # Keep mermaid's own message ("Error: Parse error on line N:", the excerpt, the caret, "Expecting ..."), drop the stack trace
                    $start = [Array]::FindIndex([string[]]$out, [Predicate[string]] { param($l) $l -match '^\s*Error:' })
                    $msg = if ($start -ge 0) {
                        @($out[$start..($out.Count - 1)] | Select-Object -First 4 | Where-Object { $_ -notmatch '^\s+at |\(\S+:\d+:\d+\)\s*$' }) -join "`n      "
                    } else { ($out | Select-Object -Last 2) -join ' ' }
                    if ($msg -match 'on line (\d+)') { $msg += "`n      (document line $($b.Start + 1 + [int]$Matches[1]))" }
                    $errors.Add("Mermaid block at line $($b.Start + 1) failed to render:`n      $msg")
                }
            }
        }
        finally { Remove-Item -Recurse -Force $tmp }
    }
}

# Personal data and secrets
for ($i = 0; $i -lt $lines.Count; $i++) {
    foreach ($m in [regex]::Matches($lines[$i], '\b[A-Za-z0-9._%+-]+@([A-Za-z0-9-]+\.)+[A-Za-z]{2,}\b')) {
        if ($m.Value -notmatch '@example\.(com|org|net)$') { $warnings.Add("Line $($i + 1): email address in the document; use a role or example.com") }
    }
    if ($lines[$i] -match '(?i)(AccountKey|SharedAccessKey|client_secret|password|pwd)\s*[=:]\s*[^\s{<]{6,}|\beyJ[A-Za-z0-9_-]{15,}\.') { $warnings.Add("Line $($i + 1): looks like a secret; name the setting instead of writing its value") }
}

# Report
$count = { param($p) @($defs.Keys | Where-Object { $_ -like "$p-*" }).Count }
Write-Host ("{0} ({1} mode): {2} FR, {3} BR, {4} NFR, {5} tests, {6} decisions, {7} risks, {8} assumptions, {9} questions, {10} Mermaid block(s)" -f `
    (Split-Path -Leaf $Path), $Mode, (& $count 'FR'), (& $count 'BR'), (& $count 'NFR'), (& $count 'T'), (& $count 'D'), (& $count 'R'), (& $count 'A'), (& $count 'Q'), $blocks.Count)
foreach ($w in $warnings) { Write-Host "WARN  $w" -ForegroundColor Yellow }
foreach ($e in $errors) { Write-Host "ERROR $e" -ForegroundColor Red }
if ($errors.Count) { Write-Host "$($errors.Count) error(s), $($warnings.Count) warning(s)." -ForegroundColor Red; exit 1 }
Write-Host "OK: no errors, $($warnings.Count) warning(s)." -ForegroundColor Green
exit 0
