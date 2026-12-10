[CmdletBinding()]
param(
    [ValidateSet('auto', 'ltsc', 'consumer')]
    [string]$Base = 'auto',
    [switch]$GetUrlOnly,
    [string]$OutFile = 'base.iso'
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

$curl = (Get-Command curl.exe -ErrorAction SilentlyContinue).Source
if (-not $curl) { $curl = (Get-Command curl -ErrorAction SilentlyContinue).Source }
if (-not $curl) { throw 'curl not found on this runner' }
$devNull = if ($IsWindows) { 'NUL' } else { '/dev/null' }

function Resolve-Link([string]$url) {
    try {
        $r = & $curl -sIL --max-time 45 -o $devNull -w '%{url_effective}' $url 2>$null
        if ($r) { return ($r | Out-String).Trim() }
    } catch { }
    return $null
}

function Find-LtscUrl {
    $pages = @(
        'https://www.microsoft.com/pt-br/evalcenter/download-windows-10-enterprise',
        'https://www.microsoft.com/en-us/evalcenter/download-windows-10-enterprise'
    )
    $links = New-Object System.Collections.Generic.List[string]
    foreach ($p in $pages) {
        try {
            $html = (Invoke-WebRequest -Uri $p -UseBasicParsing -TimeoutSec 60).Content
        } catch {
            Write-Host "eval page failed: $p"
            continue
        }
        foreach ($m in [regex]::Matches($html, 'https://go\.microsoft\.com/fwlink/\?linkid=\d+')) { $links.Add($m.Value) }
        foreach ($m in [regex]::Matches($html, 'https://software\.download\.prss\.microsoft\.com/[^"'' <]+\.iso[^"'' <]*')) { $links.Add($m.Value) }
    }
    $uniq = @($links | Select-Object -Unique)
    Write-Host "eval: $($uniq.Count) candidate links"

    $resolved = foreach ($l in $uniq) {
        $f = Resolve-Link $l
        if ($f -match '\.iso') {
            [pscustomobject]@{ Url = $f; Name = (($f -split '\?')[0] -split '/')[-1] }
        }
    }

    $pick = $resolved | Where-Object { $_.Name -match '(?i)LTSC_2021.*x64.*pt-br' } | Select-Object -First 1
    if (-not $pick) { $pick = $resolved | Where-Object { $_.Name -match '(?i)LTSC_2021.*x64' } | Select-Object -First 1 }
    return $pick
}

function Find-ConsumerUrl {
    $fido = Join-Path ([IO.Path]::GetTempPath()) 'Fido.ps1'
    if (-not (Test-Path $fido)) {
        Invoke-WebRequest -Uri 'https://raw.githubusercontent.com/pbatard/Fido/master/Fido.ps1' -OutFile $fido -UseBasicParsing
    }
    $pwsh = (Get-Process -Id $PID).Path
    foreach ($lang in @('Portuguese-Brazil', 'Portuguese (Brazil)', 'Portuguese')) {
        $out = & $pwsh -NoProfile -ExecutionPolicy Bypass -File $fido -Win 10 -Rel 22H2 -Arch x64 -Lang $lang -GetUrl 2>$null
        $u = @($out) | Where-Object { $_ -match '^https?://' } | Select-Object -Last 1
        if ($u) { return $u.Trim() }
    }
    throw 'Fido could not resolve a Windows 10 22H2 ISO'
}

$kind = $null
$url = $null

if ($Base -in @('auto', 'ltsc')) {
    Write-Host 'Trying LTSC 2021 (lightest base)...'
    $p = Find-LtscUrl
    if ($p) {
        $kind = 'ltsc'
        $url = $p.Url
        Write-Host "LTSC: $($p.Name)"
    } elseif ($Base -eq 'ltsc') {
        throw 'LTSC ISO not found on the Evaluation Center (use base=auto or consumer)'
    }
}

if (-not $url) {
    Write-Host 'Falling back to consumer Windows 10 22H2...'
    $kind = 'consumer'
    $url = Find-ConsumerUrl
    Write-Host "Consumer: $url"
}

if ($GetUrlOnly) {
    Write-Output $url
    return
}

$dir = Split-Path -Parent $OutFile
if ($dir) { New-Item -ItemType Directory -Force $dir | Out-Null }
Write-Host "Downloading ($kind) -> $OutFile"
& $curl -L --retry 5 --retry-delay 5 --fail -o $OutFile $url
if ($LASTEXITCODE -ne 0) { throw "curl download failed ($LASTEXITCODE)" }

Set-Content -NoNewline -Path (Join-Path $dir 'base-url.txt') -Value $url
Set-Content -NoNewline -Path (Join-Path $dir 'base-kind.txt') -Value $kind
Get-Item $OutFile | Format-List Name, Length
