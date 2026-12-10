[CmdletBinding()]
param(
    [ValidateSet('auto', 'ltsc', 'consumer')]
    [string]$Base = 'consumer',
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
    # Evaluation Center oficial: Windows 10 Enterprise LTSC 2021 x64 pt-BR.
    # O fwlink resolve para o CDN atual; o link direto fica como fallback.
    $fw = 'https://go.microsoft.com/fwlink/p/?LinkID=2195404&clcid=0x416&culture=pt-br&country=BR'
    $direct = 'https://software-download.microsoft.com/download/sg/444969d5-f34g-4e03-ac9d-1f9786c69161/19044.1288.211006-0501.21h2_release_svc_refresh_CLIENT_LTSC_EVAL_x64FRE_pt-br.iso'
    $f = Resolve-Link $fw
    if ($f -match '\.iso') {
        return [pscustomobject]@{ Url = $f; Name = (($f -split '\?')[0] -split '/')[-1] }
    }
    Write-Host 'fwlink nao resolveu; usando URL direta do LTSC'
    return [pscustomobject]@{ Url = $direct; Name = (($direct -split '\?')[0] -split '/')[-1] }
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
    Write-Host 'Baixando base LTSC 2021 (mais leve)...'
    $p = Find-LtscUrl
    if ($p) {
        $kind = 'ltsc'
        $url = $p.Url
        Write-Host "LTSC: $($p.Name)"
    } elseif ($Base -eq 'ltsc') {
        throw 'LTSC ISO nao encontrado (use base=auto ou consumer)'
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
if ((Get-Item $OutFile).Length -lt 3GB) { throw 'ISO baixada e pequena demais (provavel HTML de erro)' }

Set-Content -NoNewline -Path (Join-Path $dir 'base-url.txt') -Value $url
Set-Content -NoNewline -Path (Join-Path $dir 'base-kind.txt') -Value $kind
Get-Item $OutFile | Format-List Name, Length
(Get-FileHash $OutFile -Algorithm SHA256).Hash
