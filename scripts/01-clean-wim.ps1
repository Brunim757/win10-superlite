[CmdletBinding()]
param([Parameter(Mandatory)][string]$Iso)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

$work = Split-Path -Parent $Iso
$isoDir = Join-Path $work 'iso'
$rawWim = Join-Path $work 'work.wim'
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
function Remove-Victim([string]$path) {
    if (-not (Test-Path $path)) { return }
    try {
        $item = Get-Item $path
        if ($item.PSIsContainer) { & takeown.exe /f $path /r /d y 2>$null | Out-Null }
        else { & takeown.exe /f $path 2>$null | Out-Null }
        & icacls.exe $path /grant '*S-1-5-32-544:F' /t /c /q 2>$null | Out-Null
        Remove-Item $path -Recurse -Force -ErrorAction Stop
        Write-Host "deleted $path"
    } catch {
        Write-Host "FAIL del $path : $($_.Exception.Message)"
    }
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

Step 'Disable AV scanning of work dirs'
try {
    Add-MpPreference -ExclusionPath $work, $mnt -ErrorAction Stop
    Write-Host 'Defender exclusions added'
} catch {
    Write-Host 'warn: could not add Defender exclusions'
}

Step 'Extract ISO tree (without install image)'
New-Item -ItemType Directory -Force $isoDir | Out-Null
robocopy "${drive}:\" $isoDir /E /XF install.wim install.esd /NFL /NDL /NJH /NJS /NP | Out-Null
if ($LASTEXITCODE -ge 8) { throw "robocopy failed ($LASTEXITCODE)" }
# Pasta de ferramentas/suporte do ISO: nao e usada pelo setup.
Remove-Item (Join-Path $isoDir 'support') -Recurse -Force -ErrorAction SilentlyContinue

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
$imgs | ForEach-Object { Write-Host ("image {0}: {1}" -f $_.ImageIndex, $_.ImageName) }
$pick = $imgs | Where-Object { $_.ImageName -match '(?i)LTSC|EnterpriseS' } | Select-Object -First 1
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
    # OOBE precisa do CloudExperienceHost/ImmersiveControlPanel vivos; sem eles
    # o Windows cai no loop "Por que meu PC esta reiniciando?".
    $keepAppx = @(
        'Microsoft.Windows.StartMenuExperienceHost',
        'Microsoft.Windows.ShellExperienceHost',
        'Microsoft.Windows.TextInputHost',
        'Microsoft.Windows.CloudExperienceHost',
        'Microsoft.Windows.ImmersiveControlPanel',
        'Microsoft.Windows.SecureAssessmentBrowser',
        'Microsoft.Windows.CapturePicker',
        'Microsoft.AccountsControl',
        'Microsoft.AAD.BrokerPlugin',
        'Microsoft.CredDialogHost',
        'Microsoft.BioEnrollment',
        'Microsoft.ECApp',
        'Microsoft.Win32WebViewHost',
        'Microsoft.VCLibs',
        'Microsoft.UI.Xaml',
        'Microsoft.NET.Native',
        'Microsoft.Services.Store.Engagement',
        'Microsoft.Windows.Notepad',
        'Microsoft.WindowsNotepad',
        'Microsoft.WindowsCalculator',
        'Microsoft.WindowsCamera',
        'Microsoft.Windows.Photos',
        'Microsoft.Windows.Paint',
        'Microsoft.Paint',
        'Microsoft.ScreenSketch',
        'Microsoft.DesktopAppInstaller'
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
    $keepCap = @('Language\.Basic', 'Language\.Fonts\.Latn', '^Print', 'ShellComponents',
        'Microsoft\.Windows\.PowerShell', 'VBSCRIPT', 'NetFx4', 'Wallpapers', 'Notepad',
        'Paint', 'DirectX')
    if (-not $keepPrinting) { $keepCap = $keepCap | Where-Object { $_ -ne '^Print' } }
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
        'People', 'MixedReality', 'Holo', '-3D-', '3DViewer', 'Print3D', 'MSPaint',
        'Paint3D', 'Maps', 'Feedback', 'QuickAssist', 'StepsRecorder', 'Wallet',
        'Fax', 'WorkFolders', 'SMB1', 'DirectPlay', 'NFS', 'Telnet', 'Hello',
        'Biometric', 'WindowsBackup', 'SystemRestore', 'Speech', 'Narrator',
        'Magnify', 'WordPad', 'Help', 'SmartScreen', 'SecurityHealth',
        'WebExperience', 'WindowsStore', 'Store', 'StickyNotes', 'OfficeHub',
        'OneNote', 'Solitaire', 'Weather', 'News', 'GetHelp', 'Getstarted',
        'YourPhone', 'OneConnect', 'CommunicationsApps',
        'LanguageFeatures-OCR', 'LanguageFeatures-Handwriting',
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
        'Windows\System32\Recovery',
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
        'Program Files (x86)\Microsoft\EdgeWebView',
        'Windows\SystemApps\Microsoft.MicrosoftEdge_8wekyb3d8bbwe',
        'Windows\SystemApps\Microsoft.MicrosoftEdgeDevToolsClient_8wekyb3d8bbwe',
        'Windows\SystemApps\Microsoft.Windows.Cortana_cw5n1h2txyewy',
        'Windows\SystemApps\MicrosoftWindows.Client.WebExperience_cw5n1h2txyewy',
        'Windows\SystemApps\Microsoft.Windows.Search_*',
        'Windows\SystemApps\Microsoft.Windows.PeopleExperienceHost_cw5n1h2txyewy',
        'Windows\SystemApps\Microsoft.Windows.XGpuEjectDialog_cw5n1h2txyewy',
        'Windows\SystemApps\Microsoft.Windows.AppRep.ChxApp_cw5n1h2txyewy',
        'Windows\SystemApps\Microsoft.Windows.ContentDeliveryManager_cw5n1h2txyewy',
        'Program Files\Microsoft\Edge',
        'Program Files\Microsoft\EdgeUpdate',
        'Program Files\Microsoft\EdgeCore',
        'Program Files\Microsoft\EdgeWebView',
        'Windows\Help',
        'Windows\IME',
        'Windows\Speech',
        'Windows\Speech_OneCore',
        'Program Files\Internet Explorer',
        'Program Files (x86)\Internet Explorer',
        'Program Files\Windows Mail',
        'Program Files\Windows Media Player',
        'Windows\System32\OneDriveSetup.exe',
        'Windows\SysWOW64\OneDriveSetup.exe',
        'Windows\System32\MRT.exe',
        'Windows\System32\MRT',
        'Windows\System32\migwiz',
        'Windows\System32\WinSAT',
        'Windows\System32\WinREAgent',
        'Windows\System32\IME',
        'Windows\System32\Speech',
        'Windows\SysWOW64\Speech',
        'Windows\System32\InputMethod',
        'Windows\Minidump',
        'Windows\LiveKernelReports',
        'Windows\MEMORY.DMP'
    )
    foreach ($rel in $victims) {
        Get-Item (Join-Path $mnt $rel) -ErrorAction SilentlyContinue | ForEach-Object { Remove-Victim $_.FullName }
    }

    # O primeiro boot (pass specialize) executa o Sysprep e precisa deste XML.
    $specializeXml = Join-Path $mnt 'Windows\System32\Sysprep\ActionFiles\Specialize.xml'
    if (-not (Test-Path $specializeXml)) {
        throw "Sysprep ausente no WIM: $specializeXml"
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
    Copy-Item (Join-Path $PSScriptRoot 'PostOOBE.ps1') $scriptsDir -Force
    $ff = Join-Path $work 'FirefoxESR.exe'
    if (Test-Path $ff) {
        Copy-Item $ff (Join-Path $scriptsDir 'FirefoxESR.exe') -Force
        Write-Host 'Firefox ESR incluido no WIM'
    } else {
        Write-Host 'warn: FirefoxESR.exe nao encontrado; navegador nao sera incluido'
    }

    Step 'ResetBase'
    foreach ($h in 'HKLM\OFFLINE_SOFTWARE', 'HKLM\OFFLINE_SYSTEM', 'HKLM\OFFLINE_DEFAULT') {
        & reg.exe unload $h 2>$null | Out-Null
    }
    try {
        Run-Dism @("/Image:$mnt", '/Cleanup-Image', '/StartComponentCleanup', '/ResetBase')
    } catch {
        Write-Host "warn: ResetBase failed, continuing: $($_.Exception.Message)"
    }

    Step 'Unmount and commit'
    Run-Dism @('/Unmount-Image', "/MountDir:$mnt", '/Commit')
    $done = $true
} finally {
    if (-not $done -and (Test-Path (Join-Path $mnt 'Windows'))) {
        & dism.exe /Unmount-Image "/MountDir:$mnt" /Discard 2>$null | Out-Null
    }
}

Step 'Export final image as ESD (menor tamanho)'
Run-Dism @('/Export-Image', "/SourceImageFile:$rawWim", '/SourceIndex:1',
    "/DestinationImageFile:$finalEsd", '/Compress:recovery', '/CheckIntegrity')
Remove-Item $rawWim -Force

if ((Get-Item $finalEsd).Length -ge 4GB) { throw 'install.esd passou de 4 GiB' }
Get-ChildItem (Join-Path $work 'install.*') | Format-List Name, Length
