$ErrorActionPreference = 'SilentlyContinue'
New-Item -ItemType Directory -Force 'C:\Windows\Logs' | Out-Null
$log = 'C:\Windows\Logs\SuperlitePostOOBE.log'
Start-Transcript -Path $log -Append

function Reg-Dword([string]$key, [string]$name, [int]$value) {
    & reg.exe add $key /v $name /t REG_DWORD /d $value /f | Out-Null
}
function Nuke([string]$path) {
    if (-not (Test-Path $path)) { return }
    $item = Get-Item $path
    if ($item.PSIsContainer) { & takeown.exe /f $path /r /d y | Out-Null }
    else { & takeown.exe /f $path | Out-Null }
    & icacls.exe $path /grant '*S-1-5-32-544:F' /t /c /q | Out-Null
    Remove-Item $path -Recurse -Force
}

$services = @(
    'DiagTrack', 'dmwappushservice', 'WerSvc', 'WSearch', 'SysMain', 'WaaSMedicSvc',
    'wuauserv', 'UsoSvc', 'DoSvc', 'BITS', 'MapsBroker', 'XboxGipSvc', 'XblAuthManager',
    'XblGameSave', 'XboxNetApiSvc', 'RetailDemo', 'PhoneSvc', 'PcaSvc', 'WpcMonSvc',
    'Fax', 'RemoteRegistry', 'TermService', 'UmRdpService', 'SSDPSRV', 'PNRPsvc',
    'p2psvc', 'p2pimsvc', 'NaturalAuthentication', 'PushToInstall', 'InstallService',
    'WMPNetworkSvc', 'WinDefend', 'WdNisSvc', 'Sense', 'SecurityHealthService',
    'edgeupdate', 'edgeupdatem', 'MicrosoftEdgeUpdate', 'WorkFoldersSvc', 'WinRM',
    'WpnService', 'CDPSvc', 'DPS', 'WdiServiceHost', 'WdiSystemHost', 'WbioSrvc',
    'SCardSvr', 'ScDeviceEnum', 'SharedAccess', 'SstpSvc', 'dot3svc', 'icssvc', 'NcaSvc',
    'FDResPub', 'fdPHost', 'upnphost', 'lltdsvc', 'wcncsvc', 'WcnEapAuthProxy',
    'GamingServices', 'GamingServicesNet', 'WalletService'
)
foreach ($s in $services) {
    & sc.exe config $s start= disabled | Out-Null
    & sc.exe stop $s | Out-Null
}

# Per-user service templates: no instance on next logon.
foreach ($t in 'WpnUserService', 'CDPUserSvc', 'OneSyncSvc', 'UnistoreSvc', 'UserDataSvc',
    'PimIndexMaintenanceSvc', 'MessagingService', 'ContactData', 'BcastDVRUserService') {
    & sc.exe config $t start= disabled | Out-Null
    & reg.exe add "HKLM\SYSTEM\CurrentControlSet\Services\$t" /v Start /t REG_DWORD /d 4 /f | Out-Null
    Get-Service -Name "$t*" | Stop-Service -Force | Out-Null
}

# Garante a conta no grupo Administradores (imagem pt-BR).
$adminGroup = (Get-LocalGroup -SID 'S-1-5-32-544' -ErrorAction SilentlyContinue).Name
if (-not $adminGroup) { $adminGroup = 'Administradores' }
& net.exe localgroup $adminGroup Superlite /add | Out-Null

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
    '\Microsoft\Windows\UpdateOrchestrator',
    '\Microsoft\Windows\AppID',
    '\Microsoft\Windows\ApplicationData',
    '\Microsoft\Windows\Autochk',
    '\Microsoft\Windows\CertificateServicesClient',
    '\Microsoft\Windows\Chkdsk',
    '\Microsoft\Windows\CreateObjectTask',
    '\Microsoft\Windows\Device Setup',
    '\Microsoft\Windows\Diagnosis',
    '\Microsoft\Windows\EDP',
    '\Microsoft\Windows\International',
    '\Microsoft\Windows\MemoryDiagnostic',
    '\Microsoft\Windows\Mobile Broadband Accounts',
    '\Microsoft\Windows\Multimedia',
    '\Microsoft\Windows\NetTrace',
    '\Microsoft\Windows\PDC',
    '\Microsoft\Windows\rempl',
    '\Microsoft\Windows\SpacePort',
    '\Microsoft\Windows\Storage Tiers Management',
    '\Microsoft\Windows\Task Manager',
    '\Microsoft\Windows\WDI',
    '\Microsoft\Windows\WindowsBackup'
)
Get-ScheduledTask | Where-Object {
    $p = $_.TaskPath
    $taskPaths | Where-Object { $p -like "$_*" }
} | Disable-ScheduledTask | Out-Null
Get-ScheduledTask | Where-Object { $_.TaskName -match '(?i)edge|xbl|xbox|onedrive|cortana' } | Disable-ScheduledTask | Out-Null

# Background apps denied + UWP prelaunch off (RAM no logon).
& reg.exe add 'HKLM\SOFTWARE\Policies\Microsoft\Windows\AppPrivacy' /v LetAppsRunInBackground /t REG_DWORD /d 2 /f | Out-Null
Disable-MMAgent -ApplicationPreLaunch

$keep = @(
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
    'Microsoft.UI.Xaml',
    'Microsoft.VCLibs',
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
    'C:\ProgramData\Microsoft\Windows Defender'
)
foreach ($j in $junk) { Nuke $j }

Get-ChildItem 'C:\Users' -Directory | ForEach-Object { Nuke (Join-Path $_.FullName 'OneDrive') }
Nuke 'C:\Users\Public\Desktop\Microsoft Edge.lnk'

Reg-Dword 'HKLM\SOFTWARE\Policies\Microsoft\Windows Defender' DisableAntiSpyware 1
Reg-Dword 'HKLM\SOFTWARE\Policies\Microsoft\Windows Defender' DisableAntiVirus 1

& powercfg.exe /h off
& powercfg.exe /setactive 8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c
& bcdedit.exe /timeout 0

Remove-Item 'C:\Windows\Prefetch\*' -Force
Remove-Item 'C:\Windows\Temp\*' -Recurse -Force

Unregister-ScheduledTask -TaskName 'SuperlitePostOOBE' -Confirm:$false | Out-Null
Stop-Transcript
