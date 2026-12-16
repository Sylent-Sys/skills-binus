<#
.SYNOPSIS
    Removes personal data and secrets from evidence files (JSON, HAR, CSV, text) before they go into a report.

.DESCRIPTION
    Writes sanitized copies to -OutDir and never changes the input files. With -ScanOnly it writes nothing
    and lists what it would redact, by file, type and location, without printing the values themselves.
    Exit code: 0 when nothing was found (scan) or the copies were written (sanitize); 1 when -ScanOnly found
    something; 2 on bad input.

    Redacted:
      - JSON/HAR: values of sensitive field names (names, emails, phone numbers, student and staff IDs, titles,
        addresses, birth dates, passwords, tokens, keys, connection strings, meeting links), whatever the value
        type, plus sensitive HAR headers and cookies ({ "name": "Authorization", "value": ... }).
      - CSV: whole columns whose header is a sensitive field name.
      - Any text: email addresses, Indonesian mobile numbers, JWTs, bearer tokens, key=value secrets
        (AccountKey=, sig=, code=, ...), password/passcode assignments, Zoom/Teams/Meet links.
    Reported but kept unless -RedactNumbers: standalone 10-digit numbers, which may be student or staff IDs.

    It can't recognise a person's name inside free text. Read the sanitized files before attaching them.

.PARAMETER Path
    Files or folders, as a list or one comma-separated string (folders are searched recursively for .json,
    .har, .csv, .txt, .log, .md, .tsv). Output folders this script wrote are skipped inside them.
.PARAMETER OutDir
    Where to write sanitized copies, keeping relative names. Required unless -ScanOnly.
.PARAMETER ExtraKey
    More field names or CSV headers to redact, e.g. 'supervisorName,examinerName'.
.PARAMETER KeepKey
    Field names to keep even though they are on the default list, e.g. 'title' when titles aren't personal.

.EXAMPLE
    pwsh -NoProfile -File Protect-Evidence.ps1 -Path .\incident-x -OutDir .\incident-x\sanitized -ExtraKey supervisorName
.EXAMPLE
    pwsh -NoProfile -File Protect-Evidence.ps1 -Path .\incident-x\sanitized -ScanOnly
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string[]]$Path,
    [string]$OutDir,
    [switch]$ScanOnly,
    [string[]]$ExtraKey,
    [string[]]$KeepKey,
    [switch]$RedactNumbers
)

$ErrorActionPreference = 'Stop'
function Split-List([string[]]$values) { @($values | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ }) }
function Format-Key([string]$k) { ($k -replace '[\s_\-\.]', '').ToLowerInvariant() }
# Bad input exits with 2. Write-Error would end the script with exit code 1 under ErrorActionPreference Stop,
# before `exit 2` runs, so write to stderr directly.
function Stop-BadInput([string]$msg) { [Console]::Error.WriteLine($msg); exit 2 }

if (-not $ScanOnly -and -not $OutDir) { Stop-BadInput 'Give -OutDir for the sanitized copies, or use -ScanOnly.' }

$sensitiveKeys = [System.Collections.Generic.HashSet[string]]::new([string[]]@(
    'name', 'fullname', 'firstname', 'lastname', 'middlename', 'displayname', 'nickname', 'username',
    'email', 'emailaddress', 'mail', 'phone', 'phonenumber', 'mobile', 'mobilephone', 'whatsapp',
    'nim', 'binusianid', 'studentid', 'studentnumber', 'lecturerid', 'staffid', 'employeeid', 'nip', 'nik', 'nidn', 'nisn',
    'address', 'homeaddress', 'birthdate', 'dateofbirth', 'dob', 'birthplace',
    'title', 'thesistitle', 'thesistitleen', 'thesistitleid',
    'password', 'passcode', 'pwd', 'pin', 'secret', 'clientsecret', 'token', 'accesstoken', 'refreshtoken', 'idtoken',
    'apikey', 'accountkey', 'primarykey', 'secondarykey', 'privatekey', 'connectionstring', 'authorization', 'cookie',
    'meetinglink', 'meetingurl', 'zoomlink', 'zoomurl', 'joinurl',
    'grade', 'finalgrade', 'finalscore', 'gpa', 'ipk', 'ips', 'nilai', 'nilaiakhir'
))
foreach ($k in Split-List $ExtraKey) { [void]$sensitiveKeys.Add((Format-Key $k)) }
$keepKeys = @(Split-List $KeepKey | ForEach-Object { Format-Key $_ })
foreach ($k in $keepKeys) { [void]$sensitiveKeys.Remove($k) }
$personPrefix = '^(student|lecturer|supervisor|examiner|advisor|mentor|staff|employee|user|member|person|contact|parent|guardian)(name|fullname|email|mail|phone|mobile|nim|nik|nip|code|number|no)$'
$sensitiveHeaders = '^(authorization|proxy-authorization|cookie|set-cookie|x-functions-key|x-api-key|api-key|ocp-apim-subscription-key|x-ms-client-principal|code|sig|token|access_token|id_token)$'

function Test-Redacted($value) { $value -is [string] -and $value.StartsWith('[REDACTED:') }

function Test-SensitiveKey([string]$key) {
    $n = Format-Key $key
    if ($keepKeys -contains $n) { return $false }
    return $sensitiveKeys.Contains($n) -or $n -match $personPrefix
}

$textRules = [ordered]@{
    'jwt'          = '\beyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]*'
    'bearer-token' = '(?i)\bbearer\s+[A-Za-z0-9._~+/=-]{16,}'
    'key-value'    = '(?i)\b(AccountKey|SharedAccessKey|SharedAccessSignature|sig|code|key|apikey|api_key|client_secret|access_token)=[^&;\s"'']{12,}'
    'password'     = '(?i)\b(password|passcode|pwd)\s*[:=]\s*[^\s,;"'']+'
    'meeting-link' = '(?i)https?://[^\s"''<>]*(zoom\.us|teams\.microsoft\.com|teams\.live\.com|meet\.google\.com)[^\s"''<>]*'
    'email'        = '\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}\b'
    'phone'        = '(?<![\d+])(\+62|62|0)8\d{7,11}(?!\d)'
}
$idRule = '(?<![\w.-])\d{10}(?![\w.-])'

$hits = [System.Collections.Generic.List[object]]::new()
$script:currentFile = ''
function Add-Hit([string]$type, [string]$where) { $hits.Add([pscustomobject]@{ File = $script:currentFile; Type = $type; Where = $where }) }

function Protect-Text([string]$text, [string]$where) {
    foreach ($rule in $textRules.GetEnumerator()) {
        $type = $rule.Key
        $text = [regex]::Replace($text, $rule.Value, { param($m) Add-Hit $type $where; "[REDACTED:$type]" })
    }
    if ($RedactNumbers) { $text = [regex]::Replace($text, $idRule, { param($m) Add-Hit 'id-number' $where; '[REDACTED:id-number]' }) }
    else { foreach ($m in [regex]::Matches($text, $idRule)) { Add-Hit 'possible-id-number (kept)' $where } }
    return $text
}

function Protect-Node($node, [string]$where) {
    if ($node -is [System.Collections.IDictionary]) {
        $isPair = $node.Contains('name') -and $node.Contains('value') -and $node['name'] -is [string] -and $node.Count -le 4
        if ($isPair -and $node['name'] -match $sensitiveHeaders -and "$($node['value'])" -ne '' -and -not (Test-Redacted $node['value'])) {
            $node['value'] = "[REDACTED:$($node['name'])]"; Add-Hit "header:$($node['name'])" "$where.value"
        }
        foreach ($k in @($node.Keys)) {
            $v = $node[$k]
            if (Test-Redacted $v) { continue }
            if ($isPair -and $k -in 'name', 'value') { if ($v -is [string]) { $node[$k] = Protect-Text $v "$where.$k" }; continue }
            if ($null -ne $v -and "$v" -ne '' -and (Test-SensitiveKey $k)) { $node[$k] = "[REDACTED:$k]"; Add-Hit "field:$k" "$where.$k"; continue }
            $node[$k] = Protect-Node $v "$where.$k"
        }
        return $node
    }
    if ($node -is [System.Collections.IList]) {
        for ($i = 0; $i -lt $node.Count; $i++) { $node[$i] = Protect-Node $node[$i] "$where[$i]" }
        return , $node
    }
    if ($node -is [string]) { return Protect-Text $node $where }
    return $node
}

# Collect files. `pwsh -File` passes 'a,b' as one string, so split on commas here.
# Folders this script wrote (marked with $marker) are skipped when they sit inside a folder being processed.
$extensions = '.json', '.har', '.csv', '.tsv', '.txt', '.log', '.md'
$marker = '.protect-evidence'
$files = [System.Collections.Generic.List[object]]::new()
foreach ($p in Split-List $Path) {
    if (-not (Test-Path -LiteralPath $p)) { Stop-BadInput "Not found: $p" }
    $item = Get-Item -LiteralPath $p
    if ($item.PSIsContainer) {
        $base = $item.FullName
        $outFull = if ($OutDir) { [System.IO.Path]::GetFullPath($OutDir) } else { $null }
        $skipDirs = @(Get-ChildItem -LiteralPath $base -Recurse -Force -File -Filter $marker | ForEach-Object { $_.DirectoryName } | Where-Object { $_ -ne $base })
        Get-ChildItem -LiteralPath $base -Recurse -File | Where-Object { $_.Extension.ToLowerInvariant() -in $extensions } |
            Where-Object { -not $outFull -or -not $_.FullName.StartsWith($outFull, [StringComparison]::OrdinalIgnoreCase) } |
            Where-Object { $f = $_.FullName; -not ($skipDirs | Where-Object { $f.StartsWith($_ + [System.IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase) }) } |
            ForEach-Object { $files.Add([pscustomobject]@{ File = $_; Rel = [System.IO.Path]::GetRelativePath($base, $_.FullName) }) }
    }
    else { $files.Add([pscustomobject]@{ File = $item; Rel = $item.Name }) }
}
if (-not $files.Count) { Write-Host 'No evidence files found.'; exit 0 }
if (-not $ScanOnly) {
    New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
    Set-Content -LiteralPath (Join-Path $OutDir $marker) -Value 'Sanitized by Protect-Evidence.ps1. Skipped when a parent folder is processed.' -Encoding utf8NoBOM
}

$jsonParams = @{ AsHashtable = $true; NoEnumerate = $true; Depth = 200 }
if ((Get-Command ConvertFrom-Json).Parameters.ContainsKey('DateKind')) { $jsonParams.DateKind = 'String' }  # keep timestamps as written

foreach ($f in $files) {
    $script:currentFile = $f.Rel
    $ext = $f.File.Extension.ToLowerInvariant()
    $raw = [System.IO.File]::ReadAllText($f.File.FullName)
    $out = $null

    if ($ext -in '.json', '.har') {
        try { $doc = $raw | ConvertFrom-Json @jsonParams } catch { $doc = $null }
        if ($null -ne $doc) { $out = ConvertTo-Json -InputObject (Protect-Node $doc '$') -Depth 100 }
    }
    elseif ($ext -in '.csv', '.tsv') {
        $delim = if ($ext -eq '.tsv') { "`t" } else { ',' }
        $rows = @($raw | ConvertFrom-Csv -Delimiter $delim)
        if ($rows.Count) {
            $cols = $rows[0].PSObject.Properties.Name
            for ($r = 0; $r -lt $rows.Count; $r++) {
                foreach ($c in $cols) {
                    $v = $rows[$r].$c
                    if ("$v" -eq '' -or (Test-Redacted $v)) { continue }
                    if (Test-SensitiveKey $c) { $rows[$r].$c = "[REDACTED:$c]"; Add-Hit "column:$c" "row $($r + 2)" }
                    else { $rows[$r].$c = Protect-Text $v "row $($r + 2), $c" }
                }
            }
            $out = ($rows | ConvertTo-Csv -Delimiter $delim -UseQuotes AsNeeded) -join [Environment]::NewLine
        }
        else { $out = $raw }
    }
    if ($null -eq $out) {
        # Text, or JSON that didn't parse (e.g. JSON lines): line by line
        $lines = $raw -split "\r?\n"
        for ($i = 0; $i -lt $lines.Count; $i++) { $lines[$i] = Protect-Text $lines[$i] "line $($i + 1)" }
        $out = $lines -join [Environment]::NewLine
    }

    if (-not $ScanOnly) {
        $dest = Join-Path $OutDir ($f.Rel -replace '\.raw(?=\.[^.\\/]+$)', '')   # E1-x.raw.json -> E1-x.json
        New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dest) | Out-Null
        [System.IO.File]::WriteAllText($dest, $out, [System.Text.UTF8Encoding]::new($false))
    }
}

# Report: counts per file and type, first location only, never the values
$summary = $hits | Group-Object File, Type | ForEach-Object {
    [pscustomobject]@{ File = $_.Group[0].File; Type = $_.Group[0].Type; Count = $_.Count; FirstAt = $_.Group[0].Where }
} | Sort-Object File, Type
$mode = if ($ScanOnly) { 'Scan only, nothing written' } else { "Sanitized copies written to $OutDir" }
Write-Host "$mode. Files: $($files.Count)."
if ($summary) { $summary | Format-Table -AutoSize | Out-String -Width 300 | Write-Host }
else { Write-Host 'Nothing sensitive found by the patterns. Still read the files: names inside free text are not detected.' }
if (@($hits | Where-Object Type -eq 'possible-id-number (kept)').Count) {
    Write-Host 'Possible 10-digit ID numbers were kept. If they are NIM or staff numbers, rerun with -RedactNumbers.' -ForegroundColor Yellow
}
if ($ScanOnly -and $hits.Count) { exit 1 }
exit 0
