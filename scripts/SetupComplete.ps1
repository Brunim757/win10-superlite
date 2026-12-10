$ErrorActionPreference = 'SilentlyContinue'
$log = 'C:\Windows\Setup\Scripts\SetupComplete.log'
Start-Transcript -Path $log -Append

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
    'C:\Program Files\Windows Defender',
    'C:\Program Files\Windows Defender Advanced Threat Protection',
    'C:\ProgramData\Microsoft\Windows Defender',
    'C:\Windows\Panther'
)
foreach ($j in $junk) { Remove-Item $j -Recurse -Force }

Get-ChildItem 'C:\Users' -Directory | ForEach-Object {
    Remove-Item (Join-Path $_.FullName 'OneDrive') -Recurse -Force
}
Remove-Item 'C:\Users\Public\Desktop\Microsoft Edge.lnk' -Force

& reg.exe add 'HKLM\SOFTWARE\Policies\Microsoft\Windows Defender' /v DisableAntiSpyware /t REG_DWORD /d 1 /f | Out-Null
& reg.exe add 'HKLM\SOFTWARE\Policies\Microsoft\Windows Defender' /v DisableAntiVirus /t REG_DWORD /d 1 /f | Out-Null

& powercfg.exe /h off
& powercfg.exe /setactive 8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c
& bcdedit.exe /timeout 0

Stop-Transcript
Remove-Item 'C:\Windows\Setup\Scripts' -Recurse -Force
