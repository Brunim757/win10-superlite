[CmdletBinding()]
param([Parameter(Mandatory)][string]$Mount)

$ErrorActionPreference = 'Stop'
$keepDefender = $env:KEEP_DEFENDER -eq 'true'

$sw = 'HKLM:\OFFLINE_SOFTWARE'
$sy = 'HKLM:\OFFLINE_SYSTEM'
$df = 'HKLM:\OFFLINE_DEFAULT'

function Set-Dword([string]$path, [string]$name, [int]$value) {
    if (-not (Test-Path $path)) { New-Item -Path $path -Force | Out-Null }
    New-ItemProperty -Path $path -Name $name -Value $value -PropertyType DWord -Force | Out-Null
}

function Set-Str([string]$path, [string]$name, [string]$value) {
    if (-not (Test-Path $path)) { New-Item -Path $path -Force | Out-Null }
    New-ItemProperty -Path $path -Name $name -Value $value -PropertyType String -Force | Out-Null
}

function Unload-Hive([string]$key) {
    for ($i = 0; $i -lt 5; $i++) {
        & reg.exe unload $key 2>$null | Out-Null
        if ($LASTEXITCODE -eq 0) { return }
        Start-Sleep 2
    }
    Write-Host "warn: could not unload $key"
}

& reg.exe load 'HKLM\OFFLINE_SOFTWARE' (Join-Path $Mount 'Windows\System32\config\SOFTWARE') | Out-Null
if ($LASTEXITCODE -ne 0) { throw 'reg load SOFTWARE failed' }
& reg.exe load 'HKLM\OFFLINE_SYSTEM' (Join-Path $Mount 'Windows\System32\config\SYSTEM') | Out-Null
if ($LASTEXITCODE -ne 0) { throw 'reg load SYSTEM failed' }

$dfLoaded = $false
try {
    & reg.exe load 'HKLM\OFFLINE_DEFAULT' (Join-Path $Mount 'Users\Default\NTUSER.DAT') | Out-Null
    $dfLoaded = ($LASTEXITCODE -eq 0)
} catch { }

try {
    # --- telemetry ---
    $dc = "$sw\Policies\Microsoft\Windows\DataCollection"
    Set-Dword $dc AllowTelemetry 0
    Set-Dword $dc AllowDeviceNameInTelemetry 0
    Set-Dword $dc LimitDiagnosticLogCollection 1
    Set-Dword $dc LimitDumpCollection 1

    # --- cortana / search ---
    $s = "$sw\Policies\Microsoft\Windows\Windows Search"
    Set-Dword $s AllowCortana 0
    Set-Dword $s DisableWebSearch 1
    Set-Dword $s ConnectedSearchUseWeb 0
    Set-Dword $s AllowCloudSearch 0
    Set-Dword $s AllowSearchToUseLocation 0
    Set-Dword $s EnableDynamicContentInWSB 0

    # --- ads / suggestions ---
    $c = "$sw\Policies\Microsoft\Windows\CloudContent"
    Set-Dword $c DisableWindowsConsumerFeatures 1
    Set-Dword $c DisableSoftLanding 1
    Set-Dword $c DisableConsumerAccountStateContent 1
    Set-Dword $c DisableCloudOptimizedContent 1
    Set-Dword $c DisableThirdPartySuggestions 1

    $cdm = "$sw\Microsoft\Windows\CurrentVersion\ContentDeliveryManager"
    Set-Dword $cdm SilentInstalledAppsEnabled 0
    Set-Dword $cdm SoftLandingEnabled 0
    Set-Dword $cdm SystemPaneSuggestionsEnabled 0
    Set-Dword $cdm RotatingLockScreenOverlayEnabled 0
    Set-Dword $cdm PreInstalledAppsEnabled 0
    Set-Dword $cdm OemPreInstalledAppsEnabled 0
    foreach ($id in 338387, 338388, 338389, 338393, 353694, 353696) {
        Set-Dword $cdm "SubscribedContent-$($id)Enabled" 0
    }

    # --- oneDrive / widgets ---
    Set-Dword "$sw\Policies\Microsoft\Windows\OneDrive" DisableFileSyncNGSC 1
    Set-Dword "$sw\Policies\Microsoft\Dsh" AllowNewsAndInterests 0

    # --- privacy ---
    Set-Dword "$sw\Policies\Microsoft\Windows\Windows Error Reporting" Disabled 1
    Set-Dword "$sw\Policies\Microsoft\SQMClient\Windows" CEIPEnable 0
    Set-Dword "$sw\Policies\Microsoft\Windows\LocationAndSensors" DisableLocation 1
    Set-Dword "$sw\Policies\Microsoft\Windows\SettingSync" DisableSettingSync 2
    Set-Dword "$sw\Policies\Microsoft\Windows\SettingSync" DisableSettingSyncUserOverride 1
    Set-Dword "$sw\Policies\Microsoft\Windows\Messaging" AllowMessageSync 0
    Set-Dword "$sw\Microsoft\Windows\CurrentVersion\AdvertisingInfo" Enabled 0
    Set-Str "$sw\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\location" Value 'Deny'

    # --- drivers / update ---
    Set-Dword "$sw\Microsoft\Windows\CurrentVersion\DriverSearching" SearchOrderConfig 0
    Set-Dword "$sw\Policies\Microsoft\Windows\WindowsUpdate\AU" NoAutoUpdate 1

    # --- store / smartscreen / defender ---
    Set-Dword "$sw\Policies\Microsoft\WindowsStore" RemoveWindowsStore 1
    Set-Dword "$sw\Policies\Microsoft\WindowsStore" AutoDownload 2
    Set-Dword "$sw\Policies\Microsoft\Windows\System" EnableSmartScreen 0
    Set-Dword "$sw\Policies\Microsoft\Windows\Explorer" NoUseStoreOpenWith 1
    if (-not $keepDefender) {
        Set-Dword "$sw\Policies\Microsoft\Windows Defender" DisableAntiSpyware 1
        Set-Dword "$sw\Policies\Microsoft\Windows Defender" DisableAntiVirus 1
        Set-Dword "$sw\Policies\Microsoft\Windows Defender\Real-Time Protection" DisableRealtimeMonitoring 1
        Set-Dword "$sw\Policies\Microsoft\Windows Defender\Real-Time Protection" DisableBehaviorMonitoring 1
    }

    Set-Dword "$sw\Microsoft\Windows\CurrentVersion\Policies\System" NoConnectedUser 3

    # --- OEM branding ---
    $oem = "$sw\Microsoft\Windows NT\CurrentVersion\OEMInformation"
    Set-Str $oem Manufacturer 'Superlite'
    Set-Str $oem Model 'Win10 Superlite'

    # --- services ---
    $cs = (Get-ItemProperty "$sy\Select").Current
    $svcRoot = "$sy\ControlSet00$cs\Services"
    $disable = @(
        'DiagTrack', 'dmwappushservice', 'WerSvc', 'WSearch', 'SysMain', 'WaaSMedicSvc',
        'wuauserv', 'UsoSvc', 'DoSvc', 'BITS', 'MapsBroker', 'XboxGipSvc', 'XblAuthManager',
        'XblGameSave', 'XboxNetApiSvc', 'RetailDemo', 'PhoneSvc', 'PcaSvc', 'WpcMonSvc',
        'Fax', 'RemoteRegistry', 'TermService', 'UmRdpService', 'SSDPSRV', 'PNRPsvc',
        'p2psvc', 'p2pimsvc', 'NaturalAuthentication', 'PushToInstall', 'InstallService',
        'WMPNetworkSvc', 'WinRM', 'WorkFoldersSvc'
    )
    if (-not $keepDefender) {
        $disable += 'WinDefend', 'WdNisSvc', 'Sense', 'SecurityHealthService'
    }
    foreach ($name in $disable) {
        $p = Join-Path $svcRoot $name
        if (Test-Path $p) { Set-Dword $p Start 4 }
    }

    # --- new user defaults ---
    if ($dfLoaded) {
        $adv = "$df\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced"
        Set-Dword $adv HideFileExt 0
        Set-Dword $adv LaunchTo 1
        Set-Dword $adv ShowTaskViewButton 0
        Set-Dword $adv TaskbarMn 0
        Set-Dword $adv TaskbarDa 0
        Set-Dword $adv SearchboxTaskbarMode 0
        Set-Dword $adv ShowCortanaButton 0
        Set-Dword "$df\Software\Microsoft\Windows\CurrentVersion\Explorer\Serialize" StartupDelayInMSec 0
        Set-Dword "$df\Software\Microsoft\Windows\CurrentVersion\Search" BingSearchEnabled 0
        Set-Dword "$df\Software\Microsoft\Windows\CurrentVersion\Search" CortanaConsent 0
        Set-Dword "$df\Software\Microsoft\Windows\CurrentVersion\PushNotifications" ToastEnabled 0
        Set-Str "$df\Control Panel\Desktop" MenuShowDelay '0'
    }
} finally {
    if ($dfLoaded) { Unload-Hive 'HKLM\OFFLINE_DEFAULT' }
    Unload-Hive 'HKLM\OFFLINE_SYSTEM'
    Unload-Hive 'HKLM\OFFLINE_SOFTWARE'
}
