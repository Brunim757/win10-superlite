$ErrorActionPreference = 'SilentlyContinue'
$log = 'C:\Windows\Setup\Scripts\SetupComplete.log'
Start-Transcript -Path $log -Append

function Reg-Dword([string]$key, [string]$name, [int]$value) {
    & reg.exe add $key /v $name /t REG_DWORD /d $value /f | Out-Null
}
function Reg-Str([string]$key, [string]$name, [string]$value) {
    & reg.exe add $key /v $name /t REG_SZ /d $value /f | Out-Null
}
function Nuke([string]$path) {
    if (-not (Test-Path $path)) { return }
    $item = Get-Item $path
    if ($item.PSIsContainer) {
        & takeown.exe /f $path /r /d y | Out-Null
    } else {
        & takeown.exe /f $path | Out-Null
    }
    & icacls.exe $path /grant '*S-1-5-32-544:F' /t /c /q | Out-Null
    Remove-Item $path -Recurse -Force
}

# Default profile prefs (applied when Superlite profile is created)
$def = 'HKLM\SL_DEFAULT'
& reg.exe load $def 'C:\Users\Default\NTUSER.DAT' | Out-Null
if ($LASTEXITCODE -eq 0) {
    $adv = "$def\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced"
    Reg-Dword $adv HideFileExt 0
    Reg-Dword $adv LaunchTo 1
    Reg-Dword $adv ShowTaskViewButton 0
    Reg-Dword $adv TaskbarMn 0
    Reg-Dword $adv TaskbarDa 0
    Reg-Dword $adv SearchboxTaskbarMode 0
    Reg-Dword $adv ShowCortanaButton 0
    Reg-Dword "$def\Software\Microsoft\Windows\CurrentVersion\Explorer\Serialize" StartupDelayInMSec 0
    Reg-Dword "$def\Software\Microsoft\Windows\CurrentVersion\Search" BingSearchEnabled 0
    Reg-Dword "$def\Software\Microsoft\Windows\CurrentVersion\Search" CortanaConsent 0
    Reg-Dword "$def\Software\Microsoft\Windows\CurrentVersion\PushNotifications" ToastEnabled 0
    Reg-Str "$def\Control Panel\Desktop" MenuShowDelay 0
    & reg.exe unload $def | Out-Null
}

$services = @(
    'DiagTrack', 'dmwappushservice', 'WerSvc', 'WSearch', 'SysMain', 'WaaSMedicSvc',
    'wuauserv', 'UsoSvc', 'DoSvc', 'BITS', 'MapsBroker', 'XboxGipSvc', 'XblAuthManager',
    'XblGameSave', 'XboxNetApiSvc', 'RetailDemo', 'PhoneSvc', 'PcaSvc', 'WpcMonSvc',
    'Fax', 'RemoteRegistry', 'TermService', 'UmRdpService', 'SSDPSRV', 'PNRPsvc',
    'p2psvc', 'p2pimsvc', 'NaturalAuthentication', 'PushToInstall', 'InstallService',
    'WMPNetworkSvc', 'WinDefend', 'WdNisSvc', 'Sense', 'SecurityHealthService',
    'edgeupdate', 'edgeupdatem', 'MicrosoftEdgeUpdate', 'WorkFoldersSvc', 'WinRM'
)
foreach ($s in $services) {
    & sc.exe config $s start= disabled | Out-Null
    & sc.exe stop $s | Out-Null
}

$taskPaths = @(
    '\Microsoft\Windows\Application Experience',
    '\Microsoft\Windows\Customer Experience Improvement Program',
    '\Microsoft\Windows\Feedback',
    '\Microsoft\Windows\Windows Error Reporting',
    '\Microsoft\Windows\CloudExperienceHost',
    '\Microsoft\Windows\DiskDiagnostic',
    '\Microsoft\Windows\Maintenance',
    '\Microsoft\Windows\Media Center',
    '\Microsoft\Windows\Location',
    '\Microsoft\Windows\Maps',
    '\Microsoft\Windows\PI',
    '\Microsoft\Windows\Speech',
    '\Microsoft\Windows\Sysmain',
    '\Microsoft\Windows\WindowsUpdate',
    '\Microsoft\Windows\Workplace Join',
    '\Microsoft\Windows\Device Information',
    '\Microsoft\Office',
    '\Microsoft\Windows\Subscription',
    '\Microsoft\Windows\Flighting',
    '\Microsoft\Windows\SettingSync',
    '\Microsoft\Windows\WaaSMedic',
    '\Microsoft\Windows\InstallService',
    '\Microsoft\Windows\CloudRestore',
    '\Microsoft\Windows\Recovery',
    '\Microsoft\Windows\UpdateOrchestrator'
)
Get-ScheduledTask | Where-Object {
    $p = $_.TaskPath
    $taskPaths | Where-Object { $p -like "$_*" }
} | Disable-ScheduledTask | Out-Null
Get-ScheduledTask | Where-Object { $_.TaskName -match '(?i)edge|xbl|xbox|onedrive|cortana' } | Disable-ScheduledTask | Out-Null

$keep = @(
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
Get-AppxPackage -AllUsers | Where-Object {
    $n = $_.Name
    -not ($keep | Where-Object { $n -like "$_*" })
} | ForEach-Object {
    Remove-AppxPackage -Package $_.PackageFullName -AllUsers | Out-Null
}

$junk = @(
    'C:\Program Files (x86)\Microsoft\Edge',
    'C:\Program Files (x86)\Microsoft\EdgeUpdate',
    'C:\Program Files (x86)\Microsoft\EdgeCore',
    'C:\Program Files (x86)\Microsoft\EdgeWebView',
    'C:\Program Files\Windows Defender',
    'C:\Program Files\Windows Defender Advanced Threat Protection',
    'C:\ProgramData\Microsoft\Windows Defender',
    'C:\Windows\Panther'
)
foreach ($j in $junk) { Nuke $j }

Get-ChildItem 'C:\Users' -Directory | ForEach-Object { Nuke (Join-Path $_.FullName 'OneDrive') }
Nuke 'C:\Users\Public\Desktop\Microsoft Edge.lnk'

Reg-Dword 'HKLM\SOFTWARE\Policies\Microsoft\Windows Defender' DisableAntiSpyware 1
Reg-Dword 'HKLM\SOFTWARE\Policies\Microsoft\Windows Defender' DisableAntiVirus 1

& powercfg.exe /h off
& powercfg.exe /setactive 8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c
& bcdedit.exe /timeout 0

Stop-Transcript
Remove-Item 'C:\Windows\Setup\Scripts' -Recurse -Force
