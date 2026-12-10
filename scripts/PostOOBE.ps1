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
    # telemetria / diagnostico / erro
    'DiagTrack', 'dmwappushservice', 'WerSvc', 'WSearch', 'SysMain', 'PcaSvc',
    'DPS', 'WdiServiceHost', 'WdiSystemHost', 'DusmSvc', 'WwanSvc',
    'SgrmBroker', 'wisvc', 'W32Time',
    # update / entrega / instalacao em segundo plano
    'WaaSMedicSvc', 'wuauserv', 'UsoSvc', 'DoSvc', 'BITS', 'PushToInstall',
    'InstallService',
    # rede / descoberta / remoto
    'MapsBroker', 'RemoteRegistry', 'TermService', 'UmRdpService', 'WinRM',
    'SessionEnv', 'RpcLocator', 'seclogon', 'NcaSvc', 'SharedAccess', 'SstpSvc',
    'dot3svc', 'icssvc', 'RasMan', 'RemoteAccess', 'TapiSrv', 'Netlogon',
    'LanmanServer', 'lmhosts', 'WebClient', 'SSDPSRV', 'PNRPsvc', 'p2psvc',
    'p2pimsvc', 'FDResPub', 'fdPHost', 'upnphost', 'lltdsvc', 'wcncsvc',
    'WcnEapAuthProxy',
    # jogos / loja / wallet / telefone
    'XboxGipSvc', 'XblAuthManager', 'XblGameSave', 'XboxNetApiSvc',
    'GamingServices', 'GamingServicesNet', 'WalletService', 'RetailDemo',
    'PhoneSvc', 'WpcMonSvc',
    # dispositivos / seguranca que nao usamos
    'Fax', 'WbioSrvc', 'SCardSvr', 'ScDeviceEnum', 'CertPropSvc', 'NgcSvc',
    'NgcCtnrSvc', 'NaturalAuthentication', 'BDESVC', 'efs', 'AppIDSvc',
    'DsmSvc',
    # manutencao / backup / diversos
    'WMPNetworkSvc', 'WorkFoldersSvc', 'CscService', 'fhsvc', 'SrmSvc',
    'TrkWks', 'UevAgentService', 'Wecsvc', 'wercplsupport', 'wmiApSrv',
    'FontCache3.0.0.0', 'defragsvc', 'MSiSCSI', 'AJRouter', 'ALG',
    'DsSvc', 'DmEnrollmentSvc', 'lfsvc', 'SensorService', 'SensorDataService',
    'SensrSvc',
    # antivirus / edge / mozilla maintenance
    'WinDefend', 'WdNisSvc', 'Sense', 'SecurityHealthService',
    'edgeupdate', 'edgeupdatem', 'MicrosoftEdgeUpdate', 'MozillaMaintenance',
    # notificacoes / cloud
    'WpnService', 'CDPSvc'
)
foreach ($s in $services) {
    & sc.exe config $s start= disabled | Out-Null
    & sc.exe stop $s | Out-Null
}

# Per-user service templates: no instance on next logon.
foreach ($t in 'WpnUserService', 'CDPUserSvc', 'OneSyncSvc', 'UnistoreSvc', 'UserDataSvc',
    'PimIndexMaintenanceSvc', 'MessagingService', 'ContactData', 'BcastDVRUserService',
    'cbdhsvc', 'CredentialEnrollmentManagerUserSvc', 'ConsentUxUserSvc') {
    & sc.exe config $t start= disabled | Out-Null
    & reg.exe add "HKLM\SYSTEM\CurrentControlSet\Services\$t" /v Start /t REG_DWORD /d 4 /f | Out-Null
    Get-Service -Name "$t*" | Stop-Service -Force | Out-Null
}

# Garante que o usuario criado no OOBE esteja em Administradores (sem conta padrao).
$adminGroup = (Get-LocalGroup -SID 'S-1-5-32-544' -ErrorAction SilentlyContinue).Name
if (-not $adminGroup) { $adminGroup = 'Administradores' }
$currentUser = (Get-CimInstance Win32_ComputerSystem -ErrorAction SilentlyContinue).UserName
if ($currentUser) {
    $sam = $currentUser.Split('\')[-1]
    Add-LocalGroupMember -Group $adminGroup -Member $sam -ErrorAction SilentlyContinue
    Write-Host "admin: $sam -> $adminGroup"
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
    '\Microsoft\Windows\WindowsBackup',
    '\Microsoft\Windows\AppxDeploymentClient',
    '\Microsoft\Windows\WwanSvc',
    '\Microsoft\Windows\PushToInstall',
    '\Microsoft\Windows\Ras',
    '\Microsoft\Windows\NetCfg',
    '\Microsoft\Windows\Network',
    '\Microsoft\Windows\Hotspot',
    '\Microsoft\Windows\DeviceDirectoryClient',
    '\Microsoft\Windows\DUSM',
    '\Microsoft\Windows\EndOfSupport',
    '\Microsoft\Windows\ErrorDetails',
    '\Microsoft\Windows\LanguageComponentsInstaller',
    '\Microsoft\Windows\License Manager',
    '\Microsoft\Windows\Management',
    '\Microsoft\Windows\MUI',
    '\Microsoft\Windows\Power Efficiency Diagnostics',
    '\Microsoft\Windows\Registry',
    '\Microsoft\Windows\Shell',
    '\Microsoft\Windows\SoftwareProtectionPlatform',
    '\Microsoft\Windows\Time Zone',
    '\Microsoft\Windows\Wininet',
    '\Microsoft\Windows\XblGameSave',
    '\Microsoft\Windows\Xbox',
    '\Microsoft\Windows\Windows Media Sharing',
    '\Microsoft\Windows\UPnP',
    '\Microsoft\Windows\DiskFootprint',
    '\Microsoft\Windows\MRT',
    '\Microsoft\Windows\Windows Defender',
    '\Microsoft\Windows\SmartScreen'
)
Get-ScheduledTask | Where-Object {
    $p = $_.TaskPath
    $taskPaths | Where-Object { $p -like "$_*" }
} | Disable-ScheduledTask | Out-Null
Get-ScheduledTask | Where-Object { $_.TaskName -match '(?i)edge|xbl|xbox|onedrive|cortana' } | Disable-ScheduledTask | Out-Null
Get-ScheduledTask | Where-Object { $_.TaskPath -like '\Mozilla\*' } | Disable-ScheduledTask | Out-Null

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
    'Microsoft.WindowsNotepad',
    'Microsoft.WindowsCalculator',
    'Microsoft.WindowsCamera',
    'Microsoft.Windows.Photos',
    'Microsoft.Windows.Paint',
    'Microsoft.Paint',
    'Microsoft.ScreenSketch',
    'Microsoft.DesktopAppInstaller'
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
    'C:\Program Files\Microsoft\Edge',
    'C:\Program Files\Microsoft\EdgeUpdate',
    'C:\Program Files\Microsoft\EdgeCore',
    'C:\Program Files\Microsoft\EdgeWebView',
    'C:\Program Files\Windows Defender',
    'C:\Program Files\Windows Defender Advanced Threat Protection',
    'C:\ProgramData\Microsoft\Windows Defender',
    'C:\Windows\SystemApps\Microsoft.Windows.PeopleExperienceHost_cw5n1h2txyewy',
    'C:\Windows\SystemApps\Microsoft.Windows.XGpuEjectDialog_cw5n1h2txyewy',
    'C:\Windows\SystemApps\Microsoft.Windows.AppRep.ChxApp_cw5n1h2txyewy',
    'C:\Windows\SystemApps\Microsoft.Windows.ContentDeliveryManager_cw5n1h2txyewy',
    'C:\Windows\SystemApps\Microsoft.Windows.Search_cw5n1h2txyewy',
    'C:\Windows\SystemApps\Microsoft.Windows.Cortana_cw5n1h2txyewy'
)
foreach ($j in $junk) { Nuke $j }

Get-ChildItem 'C:\Users' -Directory | ForEach-Object { Nuke (Join-Path $_.FullName 'OneDrive') }
Nuke 'C:\Users\Public\Desktop\Microsoft Edge.lnk'

# Firefox ESR offline (vem dentro do ISO) + politicas de update/telemetria.
$ffSetup = 'C:\Windows\Setup\Scripts\FirefoxESR.exe'
if (Test-Path $ffSetup) {
    Write-Host 'Instalando Firefox ESR...'
    Start-Process -FilePath $ffSetup -ArgumentList '/S' -Wait -ErrorAction SilentlyContinue
    Start-Sleep -Seconds 3
    $ffExe = 'C:\Program Files\Mozilla Firefox\firefox.exe'
    if (Test-Path $ffExe) {
        $dist = 'C:\Program Files\Mozilla Firefox\distribution'
        New-Item -ItemType Directory -Force $dist | Out-Null
        $policies = @'
{
  "policies": {
    "DisableAppUpdate": true,
    "DisableTelemetry": true,
    "DisableFirefoxStudies": true,
    "DisablePocket": true,
    "DisableFirefoxAccounts": true,
    "DisableFeedbackCommands": true,
    "DisableFirefoxScreenshots": true,
    "DontCheckDefaultBrowser": true,
    "NoDefaultBookmarks": true,
    "OverrideFirstRunPage": "",
    "OverridePostUpdatePage": "",
    "Preferences": {
      "app.update.auto": false,
      "app.update.enabled": false,
      "browser.newtabpage.activity-stream.feeds.section.topstories": false,
      "browser.newtabpage.activity-stream.feeds.topsites": false,
      "browser.newtabpage.activity-stream.showSponsored": false,
      "browser.newtabpage.activity-stream.showSponsoredTopSites": false,
      "browser.search.suggest.enabled": false,
      "browser.urlbar.suggest.quicksuggest.nonsponsored": false,
      "browser.urlbar.suggest.quicksuggest.sponsored": false,
      "datareporting.healthreport.uploadEnabled": false,
      "toolkit.telemetry.enabled": false
    }
  }
}
'@
        Set-Content -Path (Join-Path $dist 'policies.json') -Value $policies -Encoding ASCII
        $ws = New-Object -ComObject WScript.Shell
        $lnk = $ws.CreateShortcut('C:\Users\Public\Desktop\Firefox ESR.lnk')
        $lnk.TargetPath = $ffExe
        $lnk.Save()
        Write-Host 'Firefox ESR instalado'
    } else {
        Write-Host 'Firefox: instalacao falhou'
    }
    & sc.exe config MozillaMaintenance start= disabled | Out-Null
    & sc.exe stop MozillaMaintenance | Out-Null
    Remove-Item $ffSetup -Force -ErrorAction SilentlyContinue
} else {
    Write-Host 'Firefox: instalador nao encontrado na imagem'
}
Get-ScheduledTask | Where-Object { $_.TaskPath -like '\Mozilla\*' } | Disable-ScheduledTask | Out-Null

Reg-Dword 'HKLM\SOFTWARE\Policies\Microsoft\Windows Defender' DisableAntiSpyware 1
Reg-Dword 'HKLM\SOFTWARE\Policies\Microsoft\Windows Defender' DisableAntiVirus 1

# Menos telemetria/agendamento em segundo plano.
Reg-Dword 'HKLM\SOFTWARE\Policies\Microsoft\Windows\AppCompat' DisableUAR 1
Reg-Dword 'HKLM\SOFTWARE\Policies\Microsoft\Windows\AppCompat' AITEnable 0
Reg-Dword 'HKLM\SOFTWARE\Policies\Microsoft\Windows\DeliveryOptimization' DODownloadMode 0
Reg-Dword 'HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate' DoNotConnectToWindowsUpdateInternetLocations 1
Reg-Dword 'HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate' DisableWindowsUpdateAccess 1
Reg-Dword 'HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU' NoAutoUpdate 1
Reg-Dword 'HKLM\SOFTWARE\Policies\Microsoft\Windows\Device Metadata' PreventDeviceMetadataFromNetwork 1
Reg-Dword 'HKLM\SOFTWARE\Policies\Microsoft\Windows\DataCollection' DoNotShowFeedbackNotifications 1
Reg-Dword 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Explorer' NoInstrumentation 1
Reg-Dword 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Explorer' AllowOnlineTips 0
Reg-Dword 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Explorer' NoRecentDocsHistory 1
Reg-Dword 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Serialize' StartupDelayInMSec 0
Reg-Dword 'HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management\PrefetchParameters' EnablePrefetcher 0
Reg-Dword 'HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management\PrefetchParameters' EnableSuperfetch 0
Reg-Dword 'HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Power' HiberbootEnabled 0
Reg-Dword 'HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon' EnableFirstLogonAnimation 0

& powercfg.exe /h off
& powercfg.exe /setactive 8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c
& bcdedit.exe /timeout 0

Remove-Item 'C:\Windows\Prefetch\*' -Force
Remove-Item 'C:\Windows\Temp\*' -Recurse -Force

Unregister-ScheduledTask -TaskName 'SuperlitePostOOBE' -Confirm:$false | Out-Null
Stop-Transcript
