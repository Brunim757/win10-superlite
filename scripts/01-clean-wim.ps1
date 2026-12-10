[CmdletBinding()]
param([Parameter(Mandatory)][string]$Iso)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

$work = Split-Path -Parent $Iso
$isoDir = Join-Path $work 'iso'
$rawWim = Join-Path $work 'work.wim'
$finalWim = Join-Path $work 'install.wim'
$finalEsd = Join-Path $work 'install.esd'
$mnt = 'C:\wim'

$kind = 'auto'
$kindFile = Join-Path $work 'base-kind.txt'
if (Test-Path $kindFile) { $kind = (Get-Content $kindFile -Raw).Trim() }

$keepPrinting = $env:KEEP_PRINTING -ne 'false'
$keepDefender = $env:KEEP_DEFENDER -eq 'true'

function Step([string]$m) { Write-Host "`n=== $m ===" }
function Run-Dism([string[]]$a) {
    & dism.exe @a
    if ($LASTEXITCODE -ne 0) { throw "dism $($a -join ' ') failed ($LASTEXITCODE)" }
}

Step 'Mount ISO'
$disk = Mount-DiskImage -ImagePath $Iso -PassThru
$drive = $null
for ($i = 0; $i -lt 20 -and -not $drive; $i++) {
    $drive = ($disk | Get-Volume).DriveLetter
    if (-not $drive) { Start-Sleep 2 }
}
if (-not $drive) { throw 'ISO did not mount' }
Write-Host "Mounted at ${drive}:"

Step 'Extract ISO tree (without install image)'
New-Item -ItemType Directory -Force $isoDir | Out-Null
robocopy "${drive}:\" $isoDir /E /XF install.wim install.esd /NFL /NDL /NJH /NJS /NP | Out-Null
if ($LASTEXITCODE -ge 8) { throw "robocopy failed ($LASTEXITCODE)" }

Step 'Copy install image from ISO'
$source = $null
foreach ($rel in 'sources\install.wim', 'sources\install.esd') {
    $p = Join-Path "${drive}:\" $rel
    if (Test-Path $p) { $source = $p; break }
}
if (-not $source) { throw 'No install.wim/install.esd found on ISO' }
$copied = Join-Path $work ('raw' + [IO.Path]::GetExtension($source))
Copy-Item $source $copied -Force
Dismount-DiskImage -ImagePath $Iso | Out-Null
Remove-Item $Iso -Force

Step 'Select edition'
$imgs = Get-WindowsImage -ImagePath $copied
$pick = $imgs | Where-Object { $_.ImageName -match '(?i)LTSC' } | Select-Object -First 1
if (-not $pick) {
    $pick = $imgs | Where-Object { $_.ImageName -match '(?i)\bPro\b' -and $_.ImageName -notmatch '(?i) N$' } | Select-Object -First 1
}
if (-not $pick) { $pick = $imgs | Select-Object -First 1 }
Write-Host ('Using {0} (index {1})' -f $pick.ImageName, $pick.ImageIndex)

Step 'Export single-edition WIM'
Run-Dism @('/Export-Image', "/SourceImageFile:$copied", "/SourceIndex:$($pick.ImageIndex)",
    "/DestinationImageFile:$rawWim", '/Compress:max')
Remove-Item $copied -Force

Step 'Mount WIM'
New-Item -ItemType Directory -Force $mnt | Out-Null
Run-Dism @('/Mount-Image', "/ImageFile:$rawWim", '/Index:1', "/MountDir:$mnt")

$done = $false
try {
    Step 'Remove provisioned Appx (keep shell essentials)'
    $keepAppx = @(
        'Microsoft.Windows.StartMenuExperienceHost',
        'Microsoft.Windows.ShellExperienceHost',
        'Microsoft.Windows.TextInputHost',
        'Microsoft.VCLibs',
        'Microsoft.UI.Xaml',
        'Microsoft.NET.Native',
        'Microsoft.Services.Store.Engagement',
        'Microsoft.Windows.Notepad',
        'Microsoft.WindowsCalculator',
        'Microsoft.Windows.Paint',
        'Microsoft.MSPaint',
        'Microsoft.ScreenSketch'
    )
    foreach ($p in Get-AppxProvisionedPackage -Path $mnt) {
        $n = $p.DisplayName
        if ($keepAppx | Where-Object { $n -like "$_*" }) {
            Write-Host "keep $n"
            continue
        }
        try {
            Remove-AppxProvisionedPackage -Path $mnt -PackageName $p.PackageName -ErrorAction Stop
            Write-Host "removed $n"
        } catch {
            Write-Host "FAIL $n : $($_.Exception.Message)"
        }
    }

    Step 'Remove leftover WindowsApps folders'
    $apps = Join-Path $mnt 'Program Files\WindowsApps'
    if (Test-Path $apps) {
        Get-ChildItem $apps -Directory | ForEach-Object {
            if ($keepAppx | Where-Object { $_.Name -like "$_*" }) { return }
            try { Remove-Item $_.FullName -Recurse -Force -ErrorAction Stop } catch { }
        }
    }

    Step 'Remove capabilities'
    $keepCap = @('Language\.', 'Printing\.', 'Microsoft\.Windows\.PowerShell', 'VBSCRIPT',
        'NetFx4', 'Wallpapers', 'Notepad', 'Paint', 'DirectX')
    if (-not $keepPrinting) { $keepCap = $keepCap | Where-Object { $_ -ne 'Printing\.' } }
    if ($keepDefender) { $keepCap += 'Defender' }
    foreach ($c in Get-WindowsCapability -Path $mnt | Where-Object State -eq 'Installed') {
        $n = $c.Name
        if ($keepCap | Where-Object { $n -match $_ }) {
            Write-Host "keep $n"
            continue
        }
        try {
            Remove-WindowsCapability -Path $mnt -Name $n -ErrorAction Stop
            Write-Host "removed $n"
        } catch {
            Write-Host "FAIL $n : $($_.Exception.Message)"
        }
    }

    Step 'Remove packages'
    $patterns = @(
        'InternetExplorer', 'MediaCenter', 'WindowsMediaPlayer', 'WMP', 'Cortana',
        'Search', 'Defender', 'Xbox', 'Zune', 'Edge', 'OneDrive', 'Skype', 'Teams',
        'People', 'MixedReality', 'Holo', '-3D-', 'Print3D', 'Maps', 'Feedback',
        'QuickAssist', 'StepsRecorder', 'Wallet', 'Fax', 'WorkFolders', 'SMB1',
        'DirectPlay', 'NFS', 'Telnet', 'Hello', 'Biometric', 'WindowsBackup',
        'SystemRestore', 'Speech', 'Narrator', 'Magnify', 'WordPad', 'Help',
        'SmartScreen', 'SecurityHealth', 'WindowsUpdateClient', 'UpdateOrchestrator',
        'WaaSMedic', 'WebExperience', 'LanguageFeatures-OCR', 'LanguageFeatures-Handwriting',
        'LanguageFeatures-Speech', 'LanguageFeatures-TextToSpeech', 'SenseClient'
    )
    if (-not $keepPrinting) { $patterns += 'Printing' }
    if ($keepDefender) {
        $patterns = $patterns | Where-Object { $_ -notin @('Defender', 'SecurityHealth', 'SenseClient') }
    }
    foreach ($p in Get-WindowsPackage -Path $mnt) {
        $n = $p.PackageName
        if ($n -match 'ServicingStack|Foundation|WinPE|SetupPlatform') { continue }
        if (-not ($patterns | Where-Object { $n -like "*$_*" })) { continue }
        try {
            Remove-WindowsPackage -Path $mnt -PackageName $n -NoRestart -ErrorAction Stop
            Write-Host "removed $n"
        } catch {
            Write-Host "FAIL $n : $($_.Exception.Message)"
        }
    }

    Step 'Delete leftovers'
    $victims = @(
        'Windows\System32\Recovery\Winre.wim',
        'Windows\System32\Recovery\ReAgent.xml',
        'Windows\WinSxS\Backup',
        'Windows\WinSxS\ManifestCache',
        'Windows\Panther',
        'Windows\SoftwareDistribution',
        'Windows\Prefetch',
        'Windows\Temp',
        'Windows\Logs',
        'Program Files\Windows Defender',
        'Program Files\Windows Defender Advanced Threat Protection',
        'ProgramData\Microsoft\Windows Defender',
        'Program Files (x86)\Microsoft\Edge',
        'Program Files (x86)\Microsoft\EdgeUpdate',
        'Program Files (x86)\Microsoft\EdgeCore',
        'Windows\SystemApps\Microsoft.MicrosoftEdge_8wekyb3d8bbwe',
        'Windows\SystemApps\Microsoft.Windows.Cortana_cw5n1h2txyewy',
        'Windows\SystemApps\MicrosoftWindows.Client.WebExperience_cw5n1h2txyewy',
        'Windows\Help',
        'Windows\IME',
        'Windows\Speech',
        'Windows\Speech_OneCore',
        'Program Files\Internet Explorer',
        'Program Files (x86)\Internet Explorer',
        'Program Files\Windows Mail',
        'Program Files\Windows Media Player',
        'Windows\System32\OneDriveSetup.exe',
        'Windows\SysWOW64\OneDriveSetup.exe'
    )
    foreach ($v in $victims) {
        $p = Join-Path $mnt $v
        if (Test-Path $p) {
            try { Remove-Item $p -Recurse -Force -ErrorAction Stop } catch { Write-Host "FAIL del $v" }
        }
    }

    Step 'Registry tweaks'
    & (Join-Path $PSScriptRoot '02-tweaks.ps1') -Mount $mnt

    Step 'Install unattend.xml'
    $unattend = Get-Content (Join-Path $PSScriptRoot 'unattend.xml') -Raw
    $userData = '<UserData><AcceptEula>true</AcceptEula></UserData>'
    if ($kind -eq 'consumer') {
        $userData = '<UserData><AcceptEula>true</AcceptEula><ProductKey><Key>VK7JG-NPHTM-C97JM-9MPGT-3V66T</Key><WillShowUI>Never</WillShowUI></ProductKey></UserData>'
    }
    $unattend = $unattend.Replace('<!--USERDATA-->', $userData)
    $panther = Join-Path $mnt 'Windows\Panther'
    New-Item -ItemType Directory -Force $panther | Out-Null
    Set-Content -Path (Join-Path $panther 'unattend.xml') -Value $unattend -Encoding UTF8

    Step 'Install SetupComplete'
    $scriptsDir = Join-Path $mnt 'Windows\Setup\Scripts'
    New-Item -ItemType Directory -Force $scriptsDir | Out-Null
    Copy-Item (Join-Path $PSScriptRoot 'SetupComplete.cmd') $scriptsDir -Force
    Copy-Item (Join-Path $PSScriptRoot 'SetupComplete.ps1') $scriptsDir -Force

    Step 'ResetBase'
    Run-Dism @("/Image:$mnt", '/Cleanup-Image', '/StartComponentCleanup', '/ResetBase')

    Step 'Unmount and commit'
    Run-Dism @('/Unmount-Image', "/MountDir:$mnt", '/Commit')
    $done = $true
} finally {
    if (-not $done -and (Test-Path (Join-Path $mnt 'Windows'))) {
        & dism.exe /Unmount-Image "/MountDir:$mnt" /Discard 2>$null | Out-Null
    }
}

Step 'Export final image'
Run-Dism @('/Export-Image', "/SourceImageFile:$rawWim", '/SourceIndex:1',
    "/DestinationImageFile:$finalWim", '/Compress:max', '/CheckIntegrity')
Remove-Item $rawWim -Force

if ((Get-Item $finalWim).Length -ge 4GB) {
    Step 'WIM >= 4 GiB, re-exporting as ESD'
    Run-Dism @('/Export-Image', "/SourceImageFile:$finalWim", '/SourceIndex:1',
        "/DestinationImageFile:$finalEsd", '/Compress:recovery')
    Remove-Item $finalWim -Force
}

Get-ChildItem (Join-Path $work 'install.*') | Format-List Name, Length
