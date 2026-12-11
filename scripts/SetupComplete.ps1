$ErrorActionPreference = 'SilentlyContinue'
New-Item -ItemType Directory -Force 'C:\Windows\Logs' | Out-Null
$log = 'C:\Windows\Logs\SuperliteSetup.log'
Start-Transcript -Path $log -Append

function Reg-Dword([string]$key, [string]$name, [int]$value) {
    & reg.exe add $key /v $name /t REG_DWORD /d $value /f | Out-Null
}
function Reg-Str([string]$key, [string]$name, [string]$value) {
    & reg.exe add $key /v $name /t REG_SZ /d $value /f | Out-Null
}

# Default profile prefs (aplicados ao primeiro usuario criado no OOBE)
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
    Reg-Dword "$def\Software\Microsoft\Windows\CurrentVersion\Explorer\VisualEffects" VisualFXSetting 2
    Reg-Dword "$def\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize" EnableTransparency 0
    & reg.exe unload $def | Out-Null
}

# Do NOT touch OOBE components here. The aggressive cleanup runs at first logon.
$action = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument '-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "C:\Windows\Setup\Scripts\PostOOBE.ps1"'
$trigger = New-ScheduledTaskTrigger -AtLogOn
$principal = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Hours 1)
Register-ScheduledTask -TaskName 'SuperlitePostOOBE' -Action $action -Trigger $trigger -Principal $principal -Settings $settings -Force | Out-Null

# Copia os logs desta fase (specialize) para diagnostico caso o OOBE falhe.
$diag = 'C:\Windows\Logs\Setup'
New-Item -ItemType Directory -Force $diag | Out-Null
Copy-Item 'C:\Windows\Panther\*.log' $diag -Force -ErrorAction SilentlyContinue
Copy-Item 'C:\Windows\Panther\UnattendGC\*.log' $diag -Force -ErrorAction SilentlyContinue
& reg.exe export 'HKLM\SYSTEM\Setup' (Join-Path $diag 'Setup.reg') /y | Out-Null

Stop-Transcript
