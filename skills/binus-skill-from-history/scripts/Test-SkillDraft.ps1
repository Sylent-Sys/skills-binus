<#
.SYNOPSIS
    Scans a draft skill (or any folder of text files) for material that must not reach a shared or public skills
    repo: secrets, personal data, internal hosts and IDs, local paths, security details, and names you pass in.

.DESCRIPTION
    Read-only. Prints one row per finding with file, line, severity, type and a preview. Secret values are never
    printed, and emails, phone numbers and ID numbers are partly masked, so the output is safe to show in a chat.

    Block (remove it; if it was ever real, the owner rotates it):
      private keys, passwords and account keys in connection strings, tokens (JWT, bearer, GitHub, AWS, Slack,
      sk-...), keys and signatures in URLs (?code=, ?sig=, ...).
    Review (generalise it into a placeholder, a "how to find it" instruction, or the user's own local notes):
      - hosts of Azure resources, subdomains of BINUS domains, Azure DevOps project URLs, IPv4 addresses
      - Azure resource names that follow the usual prefixes (rg-, func-, kv-, sql-, cosmos-, appi-, ...)
      - GUIDs (subscription, tenant, resource or record IDs)
      - email addresses, Indonesian mobile numbers, 10- and 16-digit numbers (student or staff numbers, NIK)
      - local user paths (C:\Users\<name>, /home/<name>, /Users/<name>)
      - security wording: ways around a login or check, master keys, anonymous auth, disabled TLS or
        certificate checks
      - every -Term, plus the current OS user name and the git user name and e-mail (unless -NoAutoTerm)
    Placeholders in angle brackets (<user>, <nama>) and example domains (example.com, contoso.com, *.test) are
    ignored. The scan can't recognise names, system names or session stories it wasn't told about: read the
    draft as well.

    Exit code: 0 when nothing was found, 1 when there are findings, 2 on bad input.

.PARAMETER Path
    Files or folders, as a list or one comma-separated string. Folders are searched recursively; binary files and
    files over 5 MB are skipped.
.PARAMETER Term
    Words that must not appear: the user's names and nicknames, colleagues' names, personal branch names,
    internal system or resource names. Matched case-insensitively as whole words; terms under 3 characters are
    ignored.
.PARAMETER Allow
    Substrings that are fine to publish, such as the team repo's own URL. A finding whose value contains one of
    them is left out.
.PARAMETER NoAutoTerm
    Don't add the OS user name and git identity to the terms.

.EXAMPLE
    pwsh -NoProfile -File Test-SkillDraft.ps1 -Path .\draft\binus-cek-app-settings -Term 'Budi Santoso,budis,prod-budi'
.EXAMPLE
    pwsh -NoProfile -File Test-SkillDraft.ps1 -Path skills/binus-x -Allow 'github.com/<org>/<repo>'
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string[]]$Path,
    [string[]]$Term,
    [string[]]$Allow,
    [switch]$NoAutoTerm
)

$ErrorActionPreference = 'Stop'
function Split-List([string[]]$values) { @($values | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ }) }

# Rules: type, severity, pattern, preview style (Hide, Mask or Show)
$rules = @(
    ,@('private-key',        'Block',  '-----BEGIN [A-Z ]*PRIVATE KEY-----', 'Hide')
    ,@('connection-secret',  'Block',  '(?i)\b(AccountKey|SharedAccessKey|SharedAccessSignature|Password|Pwd)\s*=\s*[^;\s<>{}$"'']{6,}', 'Hide')
    ,@('password',           'Block',  '(?i)\b(password|passcode|passwd|client_secret|clientsecret)\s*[:=]\s*["'']?[^\s"''<>{}$,;]{6,}', 'Hide')
    ,@('jwt',                'Block',  '\beyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\.', 'Hide')
    ,@('bearer-token',       'Block',  '(?i)\bbearer\s+[A-Za-z0-9._~+/=-]{20,}', 'Hide')
    ,@('key-in-url',         'Block',  '(?i)[?&](code|sig|key|apikey|api_key|access_token|token|subscription-key)=[^&\s"''<>]{12,}', 'Hide')
    ,@('vendor-token',       'Block',  '\b(gh[pousr]_[A-Za-z0-9]{30,}|AKIA[0-9A-Z]{16}|xox[abpr]-[A-Za-z0-9-]{10,}|sk-[A-Za-z0-9_-]{32,})', 'Hide')
    ,@('azure-host',         'Review', '(?i)\b[a-z0-9][a-z0-9-]*(\.[a-z0-9-]+)*\.(azurewebsites\.net|cloudapp\.azure\.com|cloudapp\.net|azure-api\.net|azurecr\.io|azurefd\.net|azureedge\.net|azurestaticapps\.net|trafficmanager\.net|vault\.azure\.net|documents\.azure\.com|(postgres|mysql)\.database\.azure\.com|database\.windows\.net|(blob|queue|table|file|dfs|web)\.core\.windows\.net|servicebus\.windows\.net|redis\.cache\.windows\.net|search\.windows\.net|cognitiveservices\.azure\.com|openai\.azure\.com|eventgrid\.azure\.net|azuredatabricks\.net)\b', 'Show')
    ,@('azure-resource',     'Review', '(?i)(?<![\w.-])(rg|func|fa|kv|sql|sqldb|cosmos|appi|apim|asp|plan|vnet|snet|nsg|redis|acr|aks|law|sb|evgt|evgd|st|srch|oai|cog)-[a-z0-9]+(-[a-z0-9]+)*(?![\w.-])', 'Show')
    ,@('binus-host',        'Review', '(?i)(?<![@\w.-])([a-z0-9-]+\.)+binus\.(ac\.id|edu|id|com|io)\b', 'Show')
    ,@('azure-devops-url',   'Review', '(?i)\b(dev\.azure\.com/[^/\s"''<>)]+/[^/\s"''<>)]+|[a-z0-9-]+\.visualstudio\.com)', 'Show')
    ,@('ipv4',               'Review', '(?<![\d.])(25[0-5]|2[0-4]\d|1?\d?\d)(\.(25[0-5]|2[0-4]\d|1?\d?\d)){3}(?![\d.])', 'Show')
    ,@('guid',               'Review', '(?i)\b[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\b', 'Show')
    ,@('email',              'Review', '\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}\b', 'Mask')
    ,@('phone',              'Review', '(?<![\d+])(\+62|62|0)8\d{7,11}(?!\d)', 'Mask')
    ,@('id-number',          'Review', '(?<![\w.-])(\d{16}|\d{10})(?![\w.-])', 'Mask')
    ,@('local-path',         'Review', '(?i)(\b[A-Z]:\\Users\\(?!<|\.\.\.|Public\\|Default\\)[^\\\s<>`"'']+|(?<![\w.~])/(home|Users)/(?!<)[a-z][a-z0-9._-]+)', 'Show')
    ,@('security-detail',    'Review', '(?i)\b(by[p]ass\w*|back[d]oor\w*|master[ _-]?key|auth(entication|orization)?[ _-]?level[ :=]*anonymous|anonymous (auth\w*|access)|AllowAnonymous|disable[ds]? (auth\w*|ssl|tls|certificate)|TrustServerCertificate\s*=\s*true|skip[ _-]?(auth\w*|ssl|tls|certificate))', 'Show')
)
$exampleDomain = '(?i)(^|[@.])(example\.(com|org|net)|contoso\.com|fabrikam\.com|[a-z0-9-]+\.(test|example|invalid|localhost))$'

# Terms: given, plus the OS user and git identity
$terms = [System.Collections.Generic.List[string]]::new()
foreach ($t in Split-List $Term) { $terms.Add($t) }
if (-not $NoAutoTerm) {
    foreach ($t in @($env:USERNAME, $env:USER)) { if ($t) { $terms.Add($t) } }
    if (Get-Command git -ErrorAction SilentlyContinue) {
        $gitName = (git config user.name 2>$null)
        $gitMail = (git config user.email 2>$null)
        if ($gitName) { $terms.Add($gitName) }
        if ($gitMail) { $terms.Add($gitMail); $terms.Add(($gitMail -split '@')[0]) }
    }
}
$terms = @($terms | Where-Object { $_.Length -ge 3 } | Sort-Object -Unique)
$allowList = @(Split-List $Allow)

function Get-Preview([string]$value, [string]$style) {
    switch ($style) {
        'Hide' { return '[hidden]' }
        'Mask' {
            if ($value -match '^([^@]+)@(.+)$') { return $Matches[1].Substring(0, 1) + '***@' + $Matches[2] }
            if ($value.Length -le 4) { return '****' }
            return $value.Substring(0, 2) + ('*' * ($value.Length - 4)) + $value.Substring($value.Length - 2)
        }
        default { if ($value.Length -gt 80) { return $value.Substring(0, 77) + '...' } return $value }
    }
}

function Test-Skip([string]$type, [System.Text.RegularExpressions.Match]$m, [string]$line) {
    $value = $m.Value
    foreach ($a in $allowList) {
        # Allowed when the finding contains an Allow entry, or sits inside one on its line
        if ($value.IndexOf($a, [StringComparison]::OrdinalIgnoreCase) -ge 0) { return $true }
        $at = $line.IndexOf($a, [StringComparison]::OrdinalIgnoreCase)
        while ($at -ge 0) {
            if ($m.Index -ge $at -and ($m.Index + $m.Length) -le ($at + $a.Length)) { return $true }
            $at = $line.IndexOf($a, $at + 1, [StringComparison]::OrdinalIgnoreCase)
        }
    }
    switch ($type) {
        'email'      { return $value -match $exampleDomain }
        'ipv4'       { return $value -match '^(127\.|0\.0\.0\.0$|255\.255\.255\.)' }
        # 499b84ac-...: the public resource ID of Azure DevOps, used with `az account get-access-token --resource`
        'guid'       { return $value -match '^0{8}-0{4}-0{4}-0{4}-0{12}$' -or ($value -replace '-', '') -match '^(.)\1+$' -or $value -eq '499b84ac-1321-427f-aa17-267ca6975798' }
    }
    return $false
}

# Collect files. `pwsh -File` passes 'a,b' as one string, so split on commas here.
# Files are shown relative to the current folder when they sit under it, otherwise with their full path.
$here = (Get-Location).ProviderPath
function Get-Rel([string]$full) {
    $rel = [System.IO.Path]::GetRelativePath($here, $full)
    if ($rel.StartsWith('..')) { $rel = $full }
    return $rel.Replace('\', '/')
}
$files = [System.Collections.Generic.List[object]]::new()
foreach ($p in Split-List $Path) {
    # Write-Error would end the script with exit code 1 under ErrorActionPreference Stop, before `exit 2`
    if (-not (Test-Path -LiteralPath $p)) { [Console]::Error.WriteLine("Not found: $p"); exit 2 }
    $item = Get-Item -LiteralPath $p
    if ($item.PSIsContainer) {
        foreach ($f in Get-ChildItem -LiteralPath $item.FullName -Recurse -File -Force) {
            if ($f.FullName -match '[\\/]\.git[\\/]') { continue }
            $files.Add([pscustomobject]@{ File = $f; Rel = Get-Rel $f.FullName })
        }
    }
    else { $files.Add([pscustomobject]@{ File = $item; Rel = Get-Rel $item.FullName }) }
}
if (-not $files.Count) { Write-Host 'No files found.'; exit 0 }

$hits = [System.Collections.Generic.List[object]]::new()
$skipped = [System.Collections.Generic.List[string]]::new()
foreach ($f in $files) {
    if ($f.File.Length -gt 5MB) { $skipped.Add("$($f.Rel) (over 5 MB)"); continue }
    $bytes = [System.IO.File]::ReadAllBytes($f.File.FullName)
    if ($bytes -contains 0) { $skipped.Add("$($f.Rel) (binary)"); continue }
    $lines = [System.Text.Encoding]::UTF8.GetString($bytes) -split "\r?\n"
    for ($i = 0; $i -lt $lines.Count; $i++) {
        $line = $lines[$i]
        if (-not $line.Trim()) { continue }
        foreach ($r in $rules) {
            foreach ($m in [regex]::Matches($line, $r[2])) {
                if (Test-Skip $r[0] $m $line) { continue }
                $hits.Add([pscustomobject]@{ File = $f.Rel; Line = $i + 1; Severity = $r[1]; Type = $r[0]; Preview = Get-Preview $m.Value $r[3] })
            }
        }
        foreach ($t in $terms) {
            $pattern = '(?i)(?<![\w])' + [regex]::Escape($t) + '(?![\w])'
            foreach ($m in [regex]::Matches($line, $pattern)) {
                if (Test-Skip 'term' $m $line) { continue }
                $hits.Add([pscustomobject]@{ File = $f.Rel; Line = $i + 1; Severity = 'Review'; Type = 'term'; Preview = $m.Value })
            }
        }
    }
}

Write-Host "Scanned $($files.Count - $skipped.Count) file(s); terms checked: $($terms.Count)."
foreach ($s in $skipped) { Write-Host "Skipped $s" -ForegroundColor DarkGray }
if (-not $hits.Count) {
    Write-Host 'Nothing found by the patterns. Still read the draft: names, system names and session stories in free text are not detected.' -ForegroundColor Green
    exit 0
}
$hits | Sort-Object @{ Expression = { $_.Severity -ne 'Block' } }, File, Line | Format-Table File, Line, Severity, Type, Preview -AutoSize | Out-String -Width 300 | Write-Host
$block = @($hits | Where-Object Severity -eq 'Block').Count
$summary = ($hits | Group-Object Type | Sort-Object Name | ForEach-Object { "$($_.Name) $($_.Count)" }) -join ', '
Write-Host "Findings: $($hits.Count) ($summary)."
if ($block) { Write-Host "$block Block finding(s): remove them. If a value was ever real, tell the user it must be rotated." -ForegroundColor Red }
exit 1
